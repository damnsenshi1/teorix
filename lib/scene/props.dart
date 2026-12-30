import 'dart:math';

import 'package:flutter/painting.dart';

import 'scene3d.dart';

/// Turdaki yol kenarı cisimleri. Genel şekillerdir, bir ülkenin resmî levhası değildir.
class Props {
  Props(this.s);
  final Scene s;
  static const _steel = 0xFF8E98A8, white = 0xFFF4F6FA, red = 0xFFE3211C, ink = 0xFF12161D;
  static int lit(int c) => Scene.glowing << 24 | (c & 0xFFFFFF);

  List<V3> _ngon(V3 c, double r, int n, double turn, V3 ux) => [for (var i = 0; i < n; i++) c + ux * (cos(turn + i * 2 * pi / n) * r) + V3.up * (sin(turn + i * 2 * pi / n) * r)];

  void _fan(List<V3> p, int color, double bias) {
    final o = [for (final v in p) s.project(v)];
    if (o.contains(null)) return;
    for (var i = 1; i < p.length - 1; i++) {
      s.quad(p[0], p[i], p[i + 1], p[i + 1], color, bias: bias);
    }
  }

  /// Direk üstünde levha; yüzü kameraya dönüktür. [sides] 3 üçgen, 8 sekizgen, 20 daire.
  void sign(V3 foot, {required int sides, required int face, required int rim, double r = .62, double height = 2.3, double turn = 0, double grow = 1, String? text, Color textColor = const Color(0xFF12161D)}) {
    if (grow <= 0) return;
    final h = height * grow, c = foot + V3(0, h, 0), ux = V3(cos(turn), 0, -sin(turn)), out = V3(sin(turn), 0, cos(turn));
    s.limb(foot, foot + V3(0, h, 0) - out * .06, .05, .05, _steel, seg: 7);
    final start = sides == 3 ? pi / 2 : sides == 8 ? pi / 8 : 0.0, k = r * grow;
    _fan(_ngon(c, k, sides, start, ux), rim, .05);
    _fan(_ngon(c + out * .015, k * (sides == 3 ? .74 : .80), sides, start, ux), face, .10);
    if (text != null && grow > .98) _later.add(() => s.label(text, textColor, c + out * .03 - V3(0, sides == 3 ? r * .10 : 0, 0), ux, V3.up, r * 1.0, r * .62));
  }

  final _later = <void Function()>[];

  /// Üçgenlerin üstüne gelecek yazılar.
  void labels() {
    for (final f in _later) {
      f();
    }
    _later.clear();
  }

  /// Trafik ışığı; [state] 0 kırmızı, 1 sarı, 2 yeşil.
  void light(V3 foot, int state, {double grow = 1}) {
    final top = foot + V3(0, 2.05 * grow, 0);
    s.limb(foot, top, .07, .07, _steel, seg: 8);
    final c = top + V3(0, .85 * grow, 0);
    s.box(c, V3(.34 * grow, 0, 0), V3(0, .92 * grow, 0), V3(0, 0, .2 * grow), 0xFF1B212B);
    const on = [0xFFFF2D22, 0xFFFFC21F, 0xFF22E27A], off = [0xFF3A1412, 0xFF3A3012, 0xFF10301F];
    for (var i = 0; i < 3; i++) {
      final p = c + V3(0, (.58 - i * .58) * grow, .215 * grow);
      _fan(_ngon(p, .235 * grow, 16, 0, const V3(1, 0, 0)), i == state ? on[i] : off[i], .12 + i * .001);
      if (i == state) {
        _later.insert(0, () {
          final o = s.project(p);
          if (o != null) s.glow(o, s.scaleAt(p) * 1.15, Color(on[i]).withValues(alpha: .42));
        });
      }
    }
  }

  /// Yolun üstünde tabela köprüsü.
  void gantry(double z, String text, {int board = 0xFF123A8C, Color ink = const Color(0xFFFFFFFF), double grow = 1, String? small, bool checks = false}) {
    if (grow <= 0) return;
    final top = 4.3 * grow;
    for (final x in [-5.0, 5.0]) {
      s.limb(V3(x, 0, z), V3(x, top + .9 * grow, z), .13, .13, _steel, seg: 8);
    }
    s.box(V3(0, top + 1.0 * grow, z - .05), const V3(5.05, 0, 0), V3(0, .08 * grow, 0), const V3(0, 0, .08), _steel);
    if (checks) {
      const n = 16;
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < 2; j++) {
          final x = -5.0 + i * 10 / n, y = top + (1.12 + j * .34) * grow;
          s.quad(V3(x, y, z), V3(x + 10 / n, y, z), V3(x + 10 / n, y + .34 * grow, z), V3(x, y + .34 * grow, z), (i + j).isEven ? white : 0xFF15181E, bias: .05);
        }
      }
    }
    final a = V3(-4.1, top - .55 * grow, z + .1), b = V3(4.1, top + .9 * grow, z + .1);
    s.quad(V3(a.x, a.y, a.z), V3(b.x, a.y, a.z), V3(b.x, b.y, a.z), V3(a.x, b.y, a.z), white, bias: .15);
    s.quad(V3(a.x + .09, a.y + .09, a.z), V3(b.x - .09, a.y + .09, a.z), V3(b.x - .09, b.y - .09, a.z), V3(a.x + .09, b.y - .09, a.z), board, bias: .2);
    if (grow < .98) return;
    _later.add(() {
      final m = V3(0, (a.y + b.y) / 2 + (small == null ? 0 : .22), z + .14);
      s.label(text, ink, m, const V3(1, 0, 0), V3.up, 7.4, small == null ? .82 : .66);
      if (small != null) s.label(small, ink.withValues(alpha: .85), m - const V3(0, .6, 0), const V3(1, 0, 0), V3.up, 7.0, .34);
    });
  }

  /// Dönen soru kartı: bir yüzü çarpı, öbür yüzü tik.
  void flipCard(V3 c, double angle, {double grow = 1}) {
    if (grow <= 0) return;
    final ux = V3(cos(angle), 0, sin(angle)), front = cos(angle) > 0, w = .78 * grow, h = 1.0 * grow, col = front ? red : 0xFF14B36B;
    final out = V3(-sin(angle), 0, cos(angle)) * (front ? 1 : -1);
    s.limb(V3(c.x, 0, c.z), V3(c.x, c.y - h, c.z), .045, .045, _steel, seg: 6);
    void rect(double a, double b, int color, double bias) => s.quad(c - ux * a - V3(0, b, 0), c + ux * a - V3(0, b, 0), c + ux * a + V3(0, b, 0), c - ux * a + V3(0, b, 0), color, bias: bias);
    rect(w, h, white, .05);
    rect(w - .08, h - .08, col, .10);
    final o = c + out * .02;
    void bar(V3 p, V3 q) {
      final d = (q - p).unit, n = d.cross(out).unit * (.10 * grow);
      s.quad(p - n, q - n, q + n, p + n, white, bias: .2);
    }

    // İşaret kameranın sağına göre çizilir; arka yüzde ters dönmez.
    final rx = front ? ux : ux * -1, k = grow;
    if (front) {
      bar(o - rx * (.36 * k) - V3(0, .36 * k, 0), o + rx * (.36 * k) + V3(0, .36 * k, 0));
      bar(o - rx * (.36 * k) + V3(0, .36 * k, 0), o + rx * (.36 * k) - V3(0, .36 * k, 0));
    } else {
      bar(o - rx * (.40 * k) + V3(0, .02 * k, 0), o - rx * (.10 * k) - V3(0, .32 * k, 0));
      bar(o - rx * (.16 * k) - V3(0, .34 * k, 0), o + rx * (.44 * k) + V3(0, .38 * k, 0));
    }
  }

  /// Havada süzülen konfeti; [t] saniye.
  void confetti(V3 center, double t, {int count = 90}) {
    const colors = [0xFFFF3131, 0xFFFFC62A, 0xFF19D37E, 0xFFFFFFFF, 0xFF1769FF];
    final r = Random(7);
    for (var i = 0; i < count; i++) {
      final a = r.nextDouble() * 2 * pi, v = 1.2 + r.nextDouble() * 3, up = 3 + r.nextDouble() * 4, life = (t - r.nextDouble() * .5) % 4.2;
      if (life < 0 || t < 0) continue;
      final p = center + V3(cos(a) * v * life * .7, up * life * .55 - .55 * life * life, sin(a) * v * life * .4);
      if (p.y < 0) continue;
      s.card(p, .13, .08 + .05 * sin(life * 9 + i), colors[i % 5], tilt: life * 4 + i);
    }
  }
}
