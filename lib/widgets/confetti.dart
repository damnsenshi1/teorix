import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Geçilen denemede bir kez yağan konfeti; biter bitmez durur.
class Confetti extends StatefulWidget {
  const Confetti({super.key});
  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: MediaQuery.disableAnimationsOf(context) ? const SizedBox.shrink() : RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _P(_c))),
      );
}

class _P extends CustomPainter {
  _P(this.c) : super(repaint: c);
  final AnimationController c;
  static const _colors = [0xFFFF3131, 0xFFFFC62A, 0xFF19D37E, 0xFFFFFFFF, 0xFF1769FF], _n = 130;

  @override
  void paint(Canvas canvas, Size size) {
    if (c.isCompleted) return;
    final t = c.value * 3.6, r = Random(11), pts = Float32List(_n * 12), cols = Int32List(_n * 6);
    for (var i = 0; i < _n; i++) {
      final left = i.isEven, vx = (.25 + r.nextDouble() * .75) * size.width * (left ? .75 : -.75), vy = -(.55 + r.nextDouble() * .75) * size.height, d = r.nextDouble() * .35, turn = r.nextDouble() * 8, w = 4 + r.nextDouble() * 5;
      final u = max(0.0, t - d), drag = (1 - exp(-1.5 * u)) / 1.5;
      final x = (left ? 0 : size.width) + vx * drag, y = size.height * .75 + vy * drag + 95 * u * u, a = turn + u * 5, h = w * 1.6 * cos(u * 7 + turn).abs() + .6;
      final ux = cos(a) * w, uy = sin(a) * w, vx2 = -sin(a) * h, vy2 = cos(a) * h, j = i * 12;
      final p = [x - ux - vx2, y - uy - vy2, x + ux - vx2, y + uy - vy2, x + ux + vx2, y + uy + vy2, x - ux - vx2, y - uy - vy2, x + ux + vx2, y + uy + vy2, x - ux + vx2, y - uy + vy2];
      for (var k = 0; k < 12; k++) {
        pts[j + k] = p[k];
      }
      final fade = ((3.6 - t) / .8).clamp(0.0, 1.0), color = Color(_colors[i % 5]).withValues(alpha: u == 0 ? 0 : fade).toARGB32();
      cols.fillRange(i * 6, i * 6 + 6, color);
    }
    final v = ui.Vertices.raw(ui.VertexMode.triangles, pts, colors: cols);
    canvas.drawVertices(v, BlendMode.dst, Paint());
    v.dispose();
  }

  @override
  bool shouldRepaint(_P old) => false;
}
