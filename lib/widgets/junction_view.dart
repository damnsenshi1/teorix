import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/traffic_sign.dart';
import '../scene/car3d.dart';
import '../scene/junction.dart';
import '../scene/scene3d.dart';
import 'traffic_sign_visual.dart';

/// Kavşağı üç boyutlu çizer. [progress] her yol kullanıcısının yolunun ne
/// kadarını aldığıdır (0 bekliyor, 1 gitti).
class JunctionPainter extends CustomPainter {
  JunctionPainter(this.j, this.progress, {this.signs = const {}, this.shaking, this.shake = 0, this.clock = 0, super.repaint});
  final Junction j;
  final Map<Mover, double> progress;

  /// Ülkenin gerçek levhaları: yield, stop, priority.
  final Map<String, TrafficSignInfo> signs;
  final Mover? shaking;
  final double shake, clock;

  static final _scene = Scene();
  static const paints = {Paint3.red: 0xFFE3211C, Paint3.blue: 0xFF1F6BFF, Paint3.yellow: 0xFFFFB800, Paint3.none: 0xFFF1F3F7};
  static Paint _p(Color c) => Paint()..color = c;
  static final _grass = _p(const Color(0xFF17402C)), _curb = _p(const Color(0xFF8E97A6)), _walk = _p(const Color(0xFF3B4657)), _road = _p(const Color(0xFF232A36)), _white = _p(const Color(0xFFE9EDF4));

  static Camera camera(Size s) => Camera(const V3(0, 25, 19.5), const V3(0, 0, .9), zoom: 1.02 * min(1.0, s.height / s.width * 1.5), middle: .5);

  /// Yol üzerindeki yer ve yön.
  static (V3, double) at(List<Point<double>> path, double k, {double from = 0}) {
    final len = [0.0];
    for (var i = 1; i < path.length; i++) {
      len.add(len.last + path[i].distanceTo(path[i - 1]));
    }
    final d = from + (len.last - from) * k.clamp(0.0, 1.0);
    var i = 1;
    while (i < path.length - 1 && len[i] < d) {
      i++;
    }
    final a = path[i - 1], b = path[i], t = ((d - len[i - 1]) / max(1e-6, len[i] - len[i - 1])).clamp(0.0, 1.0);
    return (V3(a.x + (b.x - a.x) * t, 0, a.y + (b.y - a.y) * t), atan2(-(b.x - a.x), -(b.y - a.y)));
  }

  /// Aracın durma çizgisindeki bekleme yeri (yol başından metre).
  static double start(Mover m) => switch (m.kind) { Kind.pedestrian => 1.1, Kind.tram => .2, _ => Junction.far - Junction.box - 4.0 };

  @override
  void paint(Canvas canvas, Size size) {
    final s = _scene;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    s.begin(canvas, size, camera(size));
    canvas.drawRect(Offset.zero & size, _grass);
    const b = Junction.box, f = 34.0;
    // Kaldırım, yol, çizgiler
    for (final (w, p) in [(b + 1.7, _walk), (b + .18, _curb), (b, _road)]) {
      s.ground(-w, -f, w, f, p);
      s.ground(-f, -w, f, w, p);
    }
    for (var k = 0; k < 4; k++) {
      V3 r(double x, double z) => switch (k) { 1 => V3(z, .01, -x), 2 => V3(-x, .01, -z), 3 => V3(-z, .01, x), _ => V3(x, .01, z) };
      for (var z = b + 1.2; z < f; z += 3.2) {
        s.stripe(r(0, z), r(0, z + 1.8), .16, _white);
      }
      final side = j.rules.leftHand ? -1.0 : 1.0;
      if (j.control != Control.none && (j.control == Control.allStop || j.minor(k))) {
        if (j.control == Control.giveWay) {
          for (var i = 0; i < 5; i++) {
            s.stripe(r(side * (.3 + i * .86), b + .75), r(side * (.3 + i * .86 + .5), b + .75), .42, _white);
          }
        } else {
          s.stripe(r(side * .15, b + .75), r(side * (b - .1), b + .75), .5, _white);
        }
      }
      if (j.movers.any((m) => m.kind == Kind.pedestrian && m.from == k)) {
        for (var x = -b + .5; x < b; x += 1.15) {
          s.ground(min(r(x, b + 1.1).x, r(x + .6, b + 3).x), min(r(x, b + 1.1).z, r(x + .6, b + 3).z), max(r(x, b + 1.1).x, r(x + .6, b + 3).x), max(r(x, b + 1.1).z, r(x + .6, b + 3).z), _white, .012);
        }
      }
    }
    _trees(s);
    // Gidecekleri yön okları
    for (final m in j.movers) {
      final p = progress[m] ?? 0;
      if (p > .02 || m.kind == Kind.pedestrian) continue;
      _arrow(s, m);
    }
    final order = [...j.movers]..sort((x, y) => s.depth(_place(y).$1).compareTo(s.depth(_place(x).$1)));
    s.openShadows(const Color(0xFF151A23));
    for (final m in order) {
      final (v, h) = _place(m);
      if ((progress[m] ?? 0) >= 1 || m.kind == Kind.pedestrian || m.kind == Kind.bike) continue;
      final d = V3(-sin(h), 0, -cos(h)) * (m.kind == Kind.tram ? 4.0 : 1.5);
      s.shadow(v + d + const V3(0, .7, 0), v - d + const V3(0, .7, 0), m.kind == Kind.tram ? 1.5 : 1.2);
    }
    s.closeShadows();
    for (final m in order) {
      if ((progress[m] ?? 0) >= 1) continue;
      final (v, h) = _place(m);
      switch (m.kind) {
        case Kind.pedestrian:
          _person(s, v, h);
        case Kind.bike:
          _bike(s, v, h);
        case Kind.tram:
          _tram(s, v, h);
        case Kind.ambulance:
          Car.draw(s, v, heading: h, color: 0xFFF4F6FA);
          _siren(s, v, h);
        case Kind.car:
          Car.draw(s, v, heading: h, color: paints[m.paint]!);
      }
    }
    _boards(canvas, s);
    canvas.restore();
  }

  (V3, double) _place(Mover m) {
    final (v, h) = at(j.path(m), progress[m] ?? 0, from: start(m));
    if (m != shaking) return (v, h);
    final k = sin(shake * pi * 5) * (1 - shake) * .35;
    return (v + V3(cos(h) * k, 0, -sin(h) * k), h);
  }

  static void _trees(Scene s) {
    for (final (x, z, r) in const [(-10.5, -9.5, 1.7), (-15.0, -10.8, 1.4), (10.8, -9.8, 1.6), (15.2, -11.5, 1.8), (-11.5, 9.6, 1.5), (12.0, 9.9, 1.4)]) {
      s.limb(V3(x, 0, z), V3(x, 1.2, z), .22, .18, 0xFF5B3A22, seg: 6);
      s.ball(V3(x, 2.2, z), r, 0xFF2E7D4A);
      s.ball(V3(x + r * .5, 1.8, z + r * .3), r * .7, 0xFF27693E);
    }
    s.flush();
  }

  void _arrow(Scene s, Mover m) {
    final path = j.path(m), color = Color(m.kind == Kind.car ? paints[m.paint]! : m.kind == Kind.bike ? 0xFF37E08B : 0xFFFFFFFF), p = _p(color.withValues(alpha: .92));
    final from = start(m) + (m.kind == Kind.tram ? 6.5 : m.kind == Kind.bike ? 1.6 : 2.9);
    var total = 0.0;
    for (var i = 1; i < path.length; i++) {
      total += path[i].distanceTo(path[i - 1]);
    }
    final reach = Junction.far + Junction.box + (m.move == Move.straight ? 2.6 : m.move == (j.rules.leftHand ? Move.left : Move.right) ? -3.0 : .8);
    V3 pos(double d) => at(path, (d / total).clamp(0.0, 1.0)).$1.withY(.02);
    var prev = pos(from);
    for (var d = from + .5; d <= reach; d += .5) {
      final q = pos(d);
      s.stripe(prev, q, .42, p);
      prev = q;
    }
    final tip = pos(reach + 1.5), dir = (tip - prev).unit, n = V3(-dir.z, 0, dir.x);
    s.face([tip, prev + n * .95, prev - n * .95], p);
  }

  static void _person(Scene s, V3 v, double h) {
    s.limb(v + const V3(-.16, 0, 0), v + const V3(-.06, .85, 0), .10, .12, 0xFF1B2333);
    s.limb(v + const V3(.18, 0, .12), v + const V3(.06, .85, 0), .10, .12, 0xFF1B2333);
    s.limb(v + const V3(0, .85, 0), v + const V3(0, 1.45, 0), .24, .26, 0xFFFF7A1A);
    s.ball(v + const V3(0, 1.86, 0), .23, 0xFFEBC09A);
    s.flush();
  }

  static void _bike(Scene s, V3 v, double h) {
    final t = Turn.about(V3.up, h);
    for (final z in const [-.62, .62]) {
      for (var i = 0; i < 10; i++) {
        final a = i * pi / 5, b = (i + 1) * pi / 5;
        s.limb(v + t(V3(0, .36 + sin(a) * .34, z + cos(a) * .34)), v + t(V3(0, .36 + sin(b) * .34, z + cos(b) * .34)), .05, .05, 0xFF12161D, seg: 4);
      }
    }
    s.limb(v + t(const V3(0, .36, .62)), v + t(const V3(0, .9, .1)), .05, .05, 0xFF19D37E, seg: 5);
    s.limb(v + t(const V3(0, .9, .1)), v + t(const V3(0, 1.0, -.5)), .05, .05, 0xFF19D37E, seg: 5);
    s.limb(v + t(const V3(0, .36, -.62)), v + t(const V3(0, 1.05, -.5)), .05, .05, 0xFF19D37E, seg: 5);
    s.limb(v + t(const V3(0, .95, .15)), v + t(const V3(0, 1.55, -.15)), .22, .24, 0xFF19D37E);
    s.limb(v + t(const V3(0, 1.4, -.15)), v + t(const V3(0, 1.08, -.5)), .08, .07, 0xFFEBC09A);
    s.ball(v + t(const V3(0, 1.88, -.2)), .23, 0xFFF4F6FA);
    s.flush();
  }

  static void _tram(Scene s, V3 v, double h) {
    final t = Turn.about(V3.up, h);
    s.box(v + const V3(0, 1.75, 0), t(const V3(1.25, 0, 0)), const V3(0, 1.35, 0), t(const V3(0, 0, 5.6)), 0xFFF2C230);
    s.flush();
    s.box(v + const V3(0, 2.25, 0), t(const V3(1.28, 0, 0)), const V3(0, .52, 0), t(const V3(0, 0, 5.2)), 0xFF1B2736);
    s.flush();
    s.box(v + const V3(0, 3.12, 0), t(const V3(1.2, 0, 0)), const V3(0, .06, 0), t(const V3(0, 0, 5.5)), 0xFFE9EDF4);
    s.flush();
  }

  void _siren(Scene s, V3 v, double h) {
    final t = Turn.about(V3.up, h), blink = (clock * 6).floor().isEven;
    s.box(v + t(const V3(0, 1.0, 1.5)), t(const V3(.88, 0, 0)), const V3(0, .72, 0), t(const V3(0, 0, .95)), 0xFFF4F6FA);
    s.flush();
    s.box(v + t(const V3(0, 1.74, 1.5)), t(const V3(.12, 0, 0)), const V3(0, .02, 0), t(const V3(0, 0, .5)), 0xFFE3211C);
    s.box(v + t(const V3(0, 1.76, 1.5)), t(const V3(.5, 0, 0)), const V3(0, .02, 0), t(const V3(0, 0, .13)), 0xFFE3211C);
    s.flush();
    for (final x in const [-.45, .45]) {
      final c = v + t(V3(x, 1.62, -.1)), on = (x < 0) == blink, o = s.project(c);
      s.box(c, t(const V3(.22, 0, 0)), const V3(0, .1, 0), t(const V3(0, 0, .12)), on ? 0xFF4DA3FF : 0xFF153C7A);
      s.flush();
      if (on && o != null) s.glow(o, s.scaleAt(c) * 2.4, const Color(0xAA2F8CFF));
    }
  }

  /// Levhalar kameraya dönük durur; ülkenin kendi levhasıdır.
  void _boards(Canvas canvas, Scene s) {
    if (j.control == Control.none) return;
    for (var k = 0; k < 4; k++) {
      final minor = j.minor(k), key = j.control == Control.allStop || (minor && j.control == Control.stop) ? 'stop' : minor ? 'yield' : 'priority';
      final sign = signs[key];
      if (sign == null) continue;
      final p = j.post(k), foot = V3(p.x, 0, p.y), top = V3(p.x, 2.3, p.y), a = s.project(foot), o = s.project(top);
      if (a == null || o == null) continue;
      final r = s.scaleAt(top) * 1.15;
      canvas.drawLine(a, o, Paint()
        ..color = const Color(0xFFAEB7C4)
        ..strokeWidth = r * .14);
      canvas.save();
      canvas.translate(o.dx - r, o.dy - r);
      TrafficSignPainter(sign).paint(canvas, Size.square(r * 2));
      canvas.restore();
    }
  }

  /// Dokunulan yol kullanıcısı.
  Mover? hit(Offset o, Size size, Set<Mover> gone) {
    _scene.begin(Canvas(ui.PictureRecorder()), size, camera(size));
    Mover? best;
    var near = 48.0;
    for (final m in j.movers) {
      if (gone.contains(m)) continue;
      final p = _scene.project(_place(m).$1.withY(.8));
      if (p == null) continue;
      final d = (p - o).distance;
      if (d < near) {
        near = d;
        best = m;
      }
    }
    return best;
  }

  @override
  bool shouldRepaint(JunctionPainter old) => true;
}

/// Ülkenin levhalarından kavşakta gerekenler.
Map<String, TrafficSignInfo> junctionSigns(Iterable<TrafficSignInfo> all) {
  TrafficSignInfo? by(String id) => all.where((s) => s.id == id).firstOrNull;
  final give = by('yield') ?? by('give_way'), stop = by('stop'), main = by('priority_road');
  return {if (give != null) 'yield': give, if (stop != null) 'stop': stop, if (main != null) 'priority': main};
}

/// Soru ekranındaki kavşak. [play] açılınca araçlar doğru sırayla geçer.
class JunctionView extends StatefulWidget {
  const JunctionView({super.key, required this.junction, required this.signs, this.play = false, this.label = ''});
  final Junction junction;
  final Map<String, TrafficSignInfo> signs;
  final bool play;
  final String label;

  @override
  State<JunctionView> createState() => _JunctionViewState();
}

class _JunctionViewState extends State<JunctionView> with SingleTickerProviderStateMixin {
  late final _order = widget.junction.order() ?? const <List<Mover>>[];
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: 1500 * max(1, _order.length)));

  @override
  void initState() {
    super.initState();
    if (widget.play) _start();
  }

  @override
  void didUpdateWidget(JunctionView old) {
    super.didUpdateWidget(old);
    if (widget.play && !old.play) _start();
  }

  void _start() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
      });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: widget.label,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: AspectRatio(
            aspectRatio: 1.5,
            child: RepaintBoundary(
              child: GestureDetector(
                onTap: widget.play ? _start : null,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) {
                    final n = _order.length, t = _c.value * n;
                    return CustomPaint(
                      size: Size.infinite,
                      painter: JunctionPainter(widget.junction, {
                        for (final (i, step) in _order.indexed)
                          for (final m in step) m: Curves.easeInOut.transform((t - i).clamp(0.0, 1.0)),
                      }, signs: widget.signs, clock: _c.value * 1.5 * n),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
}
