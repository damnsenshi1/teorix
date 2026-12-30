import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/traffic_sign.dart';

/// Trafik levhası: şekli [TrafficSignInfo.shape], içindeki resmi
/// [TrafficSignInfo.art], yazısı [TrafficSignInfo.symbol] belirler.
class TrafficSignVisual extends StatelessWidget {
  final TrafficSignInfo sign;
  final double size;

  const TrafficSignVisual({super.key, required this.sign, this.size = 76});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(child: CustomPaint(size: Size.square(size), painter: TrafficSignPainter(sign))),
      );
}

const _red = Color(0xFFC8161D), _blue = Color(0xFF0B4EA2), _green = Color(0xFF00703C), _ink = Color(0xFF14161A), _white = Color(0xFFFFFFFF);
const _yellow = Color(0xFFFFCD00), _orange = Color(0xFFF58220), _school = Color(0xFFC6E03A), _brown = Color(0xFF7A4A21);

/// Bütün ölçüler 100 birimlik karededir.
class TrafficSignPainter extends CustomPainter {
  const TrafficSignPainter(this.sign);
  final TrafficSignInfo sign;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100);
    _Pen(canvas).sign(sign.shape, sign.art, sign.symbol);
    canvas.restore();
  }

  @override
  bool shouldRepaint(TrafficSignPainter old) => old.sign.id != sign.id || old.sign.shape != sign.shape || old.sign.art != sign.art || old.sign.symbol != sign.symbol;
}

class _Pen {
  _Pen(this.c);
  final Canvas c;

  static Paint _p(Color x) => Paint()..color = x;
  static Paint _s(Color x, double w, [StrokeCap cap = StrokeCap.butt]) => Paint()
    ..color = x
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round;

  // ───────── Levhanın gövdesi ─────────
  void sign(String shape, String art, String text) {
    const mid = Offset(50, 50);
    switch (shape) {
      case 'octagon':
        _poly(_ngon(8, 49, math.pi / 8), _white);
        _poly(_ngon(8, 45.5, math.pi / 8), _red);
        _text(text, const Rect.fromLTWH(12, 34, 76, 32), _white);
      case 'yield':
        _round([const Offset(2, 9), const Offset(98, 9), const Offset(50, 93)], 7, _red);
        _round([const Offset(18.5, 18.5), const Offset(81.5, 18.5), const Offset(50, 74)], 3, _white);
        if (text.isNotEmpty) _text(text, const Rect.fromLTWH(30, 22, 40, 17), art == 'red' ? _red : _ink);
      case 'warning':
        _round([const Offset(50, 6), const Offset(98, 90), const Offset(2, 90)], 7, _red);
        _round([const Offset(50, 24), const Offset(82.5, 81), const Offset(17.5, 81)], 3, _white);
        _glyph(art, text, const Rect.fromLTWH(31, 40, 38, 38), _ink);
      case 'mandatory':
        _disc(mid, 49, _white);
        _disc(mid, 46.5, _blue);
        _glyph(art, text, const Rect.fromLTWH(21, 21, 58, 58), _white);
      case 'end_mandatory':
        _disc(mid, 49, _white);
        _disc(mid, 46.5, _blue);
        _glyph(art, text, const Rect.fromLTWH(21, 21, 58, 58), _white);
        c.drawLine(const Offset(82, 18), const Offset(18, 82), _s(_red, 8));
      case 'speed' || 'prohibition':
        _disc(mid, 49, _red);
        _disc(mid, 38.5, _white);
        _glyph(art, text, shape == 'speed' ? const Rect.fromLTWH(18, 28, 64, 44) : const Rect.fromLTWH(24, 24, 52, 52), _ink);
      case 'prohibition_slash':
        _disc(mid, 49, _red);
        _disc(mid, 38.5, _white);
        _glyph(art, text, const Rect.fromLTWH(25, 25, 50, 50), _ink);
        c.drawLine(const Offset(22.5, 22.5), const Offset(77.5, 77.5), _s(_red, 7.5));
      case 'end':
        _disc(mid, 49, _ink);
        _disc(mid, 47, _white);
        if (art.isNotEmpty || text.isNotEmpty) _glyph(art, text, const Rect.fromLTWH(22, 26, 56, 48), const Color(0xFF9AA0A8));
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCircle(center: mid, radius: 47)));
        for (final d in const [-9.0, -4.5, 0.0, 4.5, 9.0]) {
          c.drawLine(Offset(90 + d, 10 + d), Offset(10 + d, 90 + d), _s(_ink, 2));
        }
        c.restore();
      case 'national':
        _disc(mid, 49, _ink);
        _disc(mid, 47, _white);
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCircle(center: mid, radius: 47)));
        c.drawLine(const Offset(95, 5), const Offset(5, 95), _s(_ink, 16));
        c.restore();
      case 'no_entry':
        _disc(mid, 49, _white);
        _disc(mid, 47, _red);
        _bar(const Rect.fromLTWH(15, 41, 70, 18), _white, 2);
      case 'no_parking' || 'no_stop':
        _disc(mid, 49, _red);
        _disc(mid, 39, _blue);
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCircle(center: mid, radius: 40)));
        c.drawLine(const Offset(15, 15), const Offset(85, 85), _s(_red, 9));
        if (shape == 'no_stop') c.drawLine(const Offset(85, 15), const Offset(15, 85), _s(_red, 9));
        c.restore();
      case 'priority' || 'end_priority':
        _round([const Offset(50, 1), const Offset(99, 50), const Offset(50, 99), const Offset(1, 50)], 5, _white);
        _round([const Offset(50, 3), const Offset(97, 50), const Offset(50, 97), const Offset(3, 50)], 5, const Color(0xFF9AA0A8));
        _round([const Offset(50, 4.5), const Offset(95.5, 50), const Offset(50, 95.5), const Offset(4.5, 50)], 5, _white);
        _round([const Offset(50, 17), const Offset(83, 50), const Offset(50, 83), const Offset(17, 50)], 3, const Color(0xFFFFC400));
        if (shape == 'end_priority') {
          for (final d in const [-8.0, -4.0, 0.0, 4.0, 8.0]) {
            c.drawLine(Offset(70 + d, 24 + d), Offset(24 + d, 70 + d), _s(_ink, 1.9));
          }
        }
      case 'diamond' || 'diamond_orange' || 'pentagon':
        final fill = shape == 'diamond' ? _yellow : shape == 'pentagon' ? _school : _orange;
        final pts = shape == 'pentagon'
            ? const [Offset(50, 3), Offset(95, 42), Offset(95, 96), Offset(5, 96), Offset(5, 42)]
            : const [Offset(50, 1), Offset(99, 50), Offset(50, 99), Offset(1, 50)];
        _round(pts, 6, _ink);
        _round([for (final q in pts) mid + (q - mid) * .955], 5, fill);
        _round([for (final q in pts) mid + (q - mid) * .915], 5, _ink);
        _round([for (final q in pts) mid + (q - mid) * .885], 5, fill);
        _glyph(art, text, shape == 'pentagon' ? const Rect.fromLTWH(22, 34, 56, 54) : const Rect.fromLTWH(26, 26, 48, 48), _ink);
      case 'rail_round':
        _disc(mid, 49, _ink);
        _disc(mid, 46.5, _yellow);
        c.save();
        c.clipPath(Path()..addOval(Rect.fromCircle(center: mid, radius: 46)));
        c.drawLine(const Offset(10, 10), const Offset(90, 90), _s(_ink, 9));
        c.drawLine(const Offset(90, 10), const Offset(10, 90), _s(_ink, 9));
        c.restore();
        _text('R', const Rect.fromLTWH(5, 36, 25, 28), _ink);
        _text('R', const Rect.fromLTWH(70, 36, 25, 28), _ink);
      case 'crossbuck':
        for (final s in [1.0, -1.0]) {
          c.save();
          c.translate(50, 50);
          c.rotate(s * .62);
          if (text.isEmpty) {
            _bar(const Rect.fromLTWH(-49, -8, 98, 16), _red, 1);
            _bar(const Rect.fromLTWH(-30, -8, 60, 16), _white, 0);
          } else {
            _bar(const Rect.fromLTWH(-49, -10, 98, 20), _ink, 1);
            _bar(const Rect.fromLTWH(-47.5, -8.5, 95, 17), _white, 1);
            if (s < 0) {
              _text('RAILROAD', const Rect.fromLTWH(-44, -7, 88, 14), _ink);
            }
          }
          c.restore();
        }
      case 'us_reg' || 'plate_white':
        final wide = art.startsWith('wide');
        final r = wide ? const Rect.fromLTWH(2, 22, 96, 56) : const Rect.fromLTWH(12, 2, 76, 96);
        _bar(r, _ink, 6);
        _bar(r.deflate(1.4), _white, 5);
        _bar(r.deflate(3.2), _ink, 4);
        _bar(r.deflate(4.8), _white, 3);
        final a = wide ? art.substring(4).replaceFirst(':', '') : art;
        if (a.isEmpty) {
          _lines(text, r.deflate(10), _ink);
        } else if (text.isEmpty) {
          _glyph(a, '', Rect.fromCenter(center: r.center, width: 58, height: 58), _ink);
        } else {
          _glyph(a, '', Rect.fromLTWH(r.left + 14, r.top + 8, r.width - 28, r.height * .52), _ink);
          _lines(text, Rect.fromLTWH(r.left + 9, r.top + r.height * .64, r.width - 18, r.height * .27), _ink);
        }
      case 'us_ban':
        _bar(const Rect.fromLTWH(2, 2, 96, 96), _ink, 7);
        _bar(const Rect.fromLTWH(3.4, 3.4, 93.2, 93.2), _white, 6);
        _glyph(art, text, const Rect.fromLTWH(26, 26, 48, 48), _ink);
        c.drawCircle(mid, 38, _s(_red, 8));
        c.drawLine(const Offset(23, 23), const Offset(77, 77), _s(_red, 8));
      case 'do_not_enter':
        _bar(const Rect.fromLTWH(1, 1, 98, 98), _ink, 6);
        _bar(const Rect.fromLTWH(2.2, 2.2, 95.6, 95.6), _white, 5);
        _disc(mid, 45, _red);
        _bar(const Rect.fromLTWH(15, 42.5, 70, 15), _white, 1);
        _text('DO NOT', const Rect.fromLTWH(22, 21, 56, 17), _white);
        _text('ENTER', const Rect.fromLTWH(26, 62, 48, 17), _white);
      case 'plate_red' || 'plate_green' || 'plate_brown' || 'plate_blue' || 'plate_black' || 'plate_yellow' || 'plate_orange' || 'plate_disabled':
        final fill = switch (shape) { 'plate_red' => _red, 'plate_green' => _green, 'plate_brown' => _brown, 'plate_black' => _ink, 'plate_yellow' => _yellow, 'plate_orange' => _orange, _ => _blue };
        final ink = shape == 'plate_yellow' || shape == 'plate_orange' ? _ink : _white;
        final tall = art.startsWith('tall');
        final r = tall ? const Rect.fromLTWH(18, 2, 64, 96) : const Rect.fromLTWH(1, 20, 98, 60);
        _bar(r, ink == _ink ? _ink : _white, 7);
        _bar(r.deflate(ink == _ink ? 1.4 : 2.4), fill, 6);
        final a = tall ? art.substring(4).replaceFirst(':', '') : art;
        if (a.isEmpty) {
          _lines(text, r.deflate(9), ink);
        } else if (text.isEmpty) {
          _glyph(a, '', Rect.fromCenter(center: r.center, width: math.min(r.width, 74), height: math.min(r.height, 60) * .78), ink);
        } else {
          _glyph(a, '', Rect.fromLTWH(r.left + 6, r.top + 9, r.width * .38, r.height - 18), ink);
          _lines(text, Rect.fromLTWH(r.left + r.width * .47, r.top + 10, r.width * .47, r.height - 20), ink);
        }
      default: // info: mavi kare; art 'white:' ile başlarsa içi beyaz panellidir.
        final (bg, a) = art.startsWith('green:') ? (_green, art.substring(6)) : (_blue, art);
        _bar(const Rect.fromLTWH(3, 3, 94, 94), _white, 9);
        _bar(const Rect.fromLTWH(5.5, 5.5, 89, 89), bg, 7);
        if (a.startsWith('white:')) {
          _bar(const Rect.fromLTWH(18, 14, 64, 72), _white, 2);
          _glyph(a.substring(6), text, const Rect.fromLTWH(25, 22, 50, 56), _ink);
        } else {
          _glyph(a, text, const Rect.fromLTWH(18, 18, 64, 64), _white, bg);
        }
        if (shape == 'end_info') c.drawLine(const Offset(90, 10), const Offset(10, 90), _s(_red, 8));
    }
  }

  // ───────── Temel parçalar ─────────
  void _disc(Offset o, double r, Color x) => c.drawCircle(o, r, _p(x));
  void _bar(Rect r, Color x, double k) => c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(k)), _p(x));
  void _poly(List<Offset> p, Color x) => c.drawPath(Path()..addPolygon(p, true), _p(x));
  static List<Offset> _ngon(int n, double r, double turn) => [for (var i = 0; i < n; i++) Offset(50 + r * math.cos(turn + i * 2 * math.pi / n), 50 + r * math.sin(turn + i * 2 * math.pi / n))];

  /// Köşesi yuvarlak çokgen.
  void _round(List<Offset> p, double r, Color x) {
    final path = Path();
    for (var i = 0; i < p.length; i++) {
      final q = p[i], a = p[(i - 1 + p.length) % p.length], b = p[(i + 1) % p.length];
      final u = q + (a - q) / (a - q).distance * r, v = q + (b - q) / (b - q).distance * r;
      i == 0 ? path.moveTo(u.dx, u.dy) : path.lineTo(u.dx, u.dy);
      path.quadraticBezierTo(q.dx, q.dy, v.dx, v.dy);
    }
    c.drawPath(path..close(), _p(x));
  }

  void _text(String t, Rect r, Color x) {
    if (t.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontFamily: 'Overpass', color: x, fontSize: 40, height: 1, fontWeight: FontWeight.w900, letterSpacing: -.5)),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    final k = math.min(r.width / tp.width, r.height / (tp.height * .74));
    c.save();
    c.translate(r.center.dx, r.center.dy);
    c.scale(k);
    tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    c.restore();
    tp.dispose();
  }

  /// Satırlar '/' ile ayrılır; '#' ile başlayan satır iki kat büyüktür.
  void _lines(String t, Rect r, Color x) {
    final rows = t.split('/'), total = rows.fold<double>(0, (s, l) => s + (l.startsWith('#') ? 2.1 : 1));
    var y = r.top;
    for (final l in rows) {
      final big = l.startsWith('#'), h = r.height / total * (big ? 2.1 : 1);
      _text(big ? l.substring(1) : l, Rect.fromLTWH(r.left, y + h * .09, r.width, h * .82), x);
      y += h;
    }
  }

  static const _icons = <String, IconData>{
    'ped': Icons.directions_walk_rounded, 'bike': Icons.pedal_bike_rounded, 'moto': Icons.two_wheeler_rounded, 'moped': Icons.moped_rounded,
    'truck': Icons.local_shipping_rounded, 'bus': Icons.directions_bus_rounded, 'tractor': Icons.agriculture_rounded, 'plane': Icons.flight_rounded,
    'train': Icons.train_rounded, 'tram': Icons.tram_rounded, 'fuel': Icons.local_gas_station_rounded, 'phone': Icons.phone_rounded, 'bed': Icons.hotel_rounded,
    'food': Icons.restaurant_rounded, 'charge': Icons.ev_station_rounded, 'wheelchair': Icons.accessible_rounded, 'horn': Icons.volume_up_rounded, 'wrench': Icons.build_rounded,
    'ice': Icons.ac_unit_rounded, 'camera': Icons.photo_camera_rounded, 'worker': Icons.engineering_rounded, 'cup': Icons.local_cafe_rounded, 'tent': Icons.cabin_rounded, 'wc': Icons.wc_rounded, 'fire': Icons.local_fire_department_rounded, 'ship': Icons.directions_boat_rounded,
  };

  void _icon(IconData i, Rect r, Color x, {bool flip = false}) {
    final tp = TextPainter(
      text: TextSpan(text: String.fromCharCode(i.codePoint), style: TextStyle(fontFamily: i.fontFamily, package: i.fontPackage, fontSize: 48, height: 1, color: x)),
      textDirection: TextDirection.ltr,
    )..layout();
    final k = math.min(r.width, r.height) / 48 * 1.12;
    c.save();
    c.translate(r.center.dx, r.center.dy);
    c.scale(flip ? -k : k, k);
    tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    c.restore();
    tp.dispose();
  }

  // ───────── İçteki resimler ─────────
  /// Birden çok resim '+' ile yan yana gelir. [hole] resmin zemin rengidir.
  void _glyph(String art, String text, Rect r, Color x, [Color? hole]) {
    if (art.isEmpty) {
      _text(text, r, x);
      return;
    }
    final parts = art.split('+');
    if (parts.length > 1) {
      final w = r.width / parts.length;
      for (final (i, a) in parts.indexed) {
        _glyph(a, text, Rect.fromLTWH(r.left + i * w - w * .06, r.top, w * 1.12, r.height), x, hole);
      }
      return;
    }
    final icon = _icons[art];
    if (icon != null) {
      _icon(icon, r, x);
      return;
    }
    c.save();
    c.translate(r.left, r.top);
    c.scale(r.width / 100, r.height / 100);
    _draw(art, text, x, hole ?? _white);
    c.restore();
  }

  void _line(List<double> v, Color x, double w, [StrokeCap cap = StrokeCap.butt]) {
    final p = Path()..moveTo(v[0], v[1]);
    for (var i = 2; i < v.length; i += 2) {
      p.lineTo(v[i], v[i + 1]);
    }
    c.drawPath(p, _s(x, w, cap)..strokeJoin = StrokeJoin.miter);
  }

  void _fill(List<double> v, Color x) => _poly([for (var i = 0; i < v.length; i += 2) Offset(v[i], v[i + 1])], x);

  /// Ok ucu; [a] derece, 0 sağ, 90 aşağı.
  void _tip(double px, double py, double a, Color x, [double k = 22]) {
    c.save();
    c.translate(px, py);
    c.rotate(a * math.pi / 180);
    _fill([k, 0, -k * .35, -k * .95, -k * .35, k * .95], x);
    c.restore();
  }

  void _car(Color x, Rect r, Color hole) {
    c.save();
    c.translate(r.left, r.top);
    c.scale(r.width / 100, r.height / 100);
    // Karşıdan otomobil
    c.drawPath(Path()
      ..moveTo(8, 88)
      ..lineTo(8, 52)
      ..quadraticBezierTo(8, 44, 16, 42)
      ..lineTo(26, 16)
      ..quadraticBezierTo(28, 10, 36, 10)
      ..lineTo(64, 10)
      ..quadraticBezierTo(72, 10, 74, 16)
      ..lineTo(84, 42)
      ..quadraticBezierTo(92, 44, 92, 52)
      ..lineTo(92, 88)
      ..lineTo(76, 88)
      ..lineTo(76, 78)
      ..lineTo(24, 78)
      ..lineTo(24, 88)
      ..close(), _p(x));
    _fill([27, 41, 34, 20, 66, 20, 73, 41], hole);
    _disc(const Offset(23, 58), 7, hole);
    _disc(const Offset(77, 58), 7, hole);
    c.restore();
  }

  void _lorry(Color x, Rect r, Color hole) {
    c.save();
    c.translate(r.left, r.top);
    c.scale(r.width / 100, r.height / 100);
    _bar(const Rect.fromLTWH(8, 2, 84, 80), x, 4);
    _bar(const Rect.fromLTWH(18, 20, 64, 26), hole, 2);
    _bar(const Rect.fromLTWH(12, 80, 18, 18), x, 2);
    _bar(const Rect.fromLTWH(70, 80, 18, 18), x, 2);
    _disc(const Offset(23, 64), 6, hole);
    _disc(const Offset(77, 64), 6, hole);
    c.restore();
  }

  void _measure(String text, bool across, Color x, bool vertical) {
    // Ölçü levhası: iki üçgen ok ve aradaki yazı.
    if (vertical) {
      _fill([50, 24, 32, 0, 68, 0], x);
      _fill([50, 76, 32, 100, 68, 100], x);
      _text(text, const Rect.fromLTWH(2, 32, 96, 36), x);
    } else {
      _fill([24, 50, 0, 32, 0, 68], x);
      _fill([76, 50, 100, 32, 100, 68], x);
      _text(text, const Rect.fromLTWH(26, 32, 48, 36), x);
    }
  }

  void _draw(String art, String text, Color x, Color hole) {
    if (art.startsWith('speed')) {
      _disc(const Offset(50, 50), 50, _red);
      _disc(const Offset(50, 50), 39, _white);
      _text(art.substring(5), const Rect.fromLTWH(20, 28, 60, 44), _ink);
      return;
    }
    switch (art) {
      case 'up':
        _line([50, 100, 50, 34], x, 17);
        _tip(50, 25, -90, x, 27);
      case 'down':
        _line([50, 0, 50, 66], x, 17);
        _tip(50, 75, 90, x, 27);
      case 'left':
        _line([100, 50, 34, 50], x, 17);
        _tip(25, 50, 180, x, 27);
      case 'right':
        _line([0, 50, 66, 50], x, 17);
        _tip(75, 50, 0, x, 27);
      case 'turn_left' || 'turn_right':
        c.save();
        if (art == 'turn_right') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        c.drawPath(Path()
          ..moveTo(70, 100)
          ..lineTo(70, 52)
          ..quadraticBezierTo(70, 34, 52, 34)
          ..lineTo(36, 34), _s(x, 16));
        _tip(26, 34, 180, x, 25);
        c.restore();
      case 'up_left' || 'up_right':
        c.save();
        if (art == 'up_right') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        _line([62, 100, 62, 30], x, 14);
        _tip(62, 20, -90, x, 21);
        c.drawPath(Path()
          ..moveTo(62, 84)
          ..quadraticBezierTo(62, 60, 40, 60)
          ..lineTo(28, 60), _s(x, 14));
        _tip(18, 60, 180, x, 21);
        c.restore();
      case 'left_right':
        c.drawPath(Path()
          ..moveTo(50, 100)
          ..lineTo(50, 66)
          ..quadraticBezierTo(50, 44, 26, 44)
          ..moveTo(50, 66)
          ..quadraticBezierTo(50, 44, 74, 44), _s(x, 14));
        _tip(18, 44, 180, x, 21);
        _tip(82, 44, 0, x, 21);
      case 'keep_right':
        _line([14, 14, 66, 66], x, 18);
        _tip(72, 72, 45, x, 29);
      case 'keep_left':
        _line([86, 14, 34, 66], x, 18);
        _tip(28, 72, 135, x, 29);
      case 'keep_both':
        _line([42, 12, 20, 66], x, 13);
        _tip(15, 76, 112, x, 20);
        _line([58, 12, 80, 66], x, 13);
        _tip(85, 76, 68, x, 20);
      case 'uturn' || 'uturn_right':
        c.save();
        if (art == 'uturn_right') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        c.drawPath(Path()
          ..moveTo(76, 100)
          ..lineTo(76, 40)
          ..arcToPoint(const Offset(28, 40), radius: const Radius.circular(24), clockwise: false)
          ..lineTo(28, 62), _s(x, 15));
        _tip(28, 74, 90, x, 23);
        c.restore();
      case 'round_ccw' || 'round_cw':
        c.save();
        if (art == 'round_cw') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        for (var i = 0; i < 3; i++) {
          c.save();
          c.translate(50, 50);
          c.rotate(i * 2 * math.pi / 3);
          c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 35), .55, -1.25, false, _s(x, 13));
          final a = .55 - 1.32;
          _tip(35 * math.cos(a), 35 * math.sin(a), a * 180 / math.pi - 90, x, 18);
          c.restore();
        }
        c.restore();
      case 'curve_left' || 'curve_right':
        c.save();
        if (art == 'curve_right') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        c.drawPath(Path()
          ..moveTo(66, 100)
          ..lineTo(66, 62)
          ..quadraticBezierTo(66, 46, 50, 36)
          ..lineTo(40, 30), _s(x, 14));
        _tip(32, 24, -148, x, 23);
        c.restore();
      case 'sharp_left' || 'sharp_right':
        c.save();
        if (art == 'sharp_right') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        _line([70, 100, 70, 38, 36, 38], x, 14);
        _tip(26, 38, 180, x, 23);
        c.restore();
      case 'bends_left' || 'bends_right':
        c.save();
        if (art == 'bends_right') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        c.drawPath(Path()
          ..moveTo(58, 100)
          ..lineTo(58, 82)
          ..lineTo(34, 62)
          ..lineTo(64, 40)
          ..lineTo(46, 24), _s(x, 13)..strokeJoin = StrokeJoin.round);
        _tip(40, 16, -132, x, 20);
        c.restore();
      case 'chevrons':
        for (final d in const [0.0, 34.0, 68.0]) {
          _fill([d, 10, d + 16, 10, d + 34, 50, d + 16, 90, d, 90, d + 18, 50], x);
        }
      case 'cross':
        _line([50, 2, 50, 98], x, 17);
        _line([4, 50, 96, 50], x, 17);
      case 'cross_x':
        _line([12, 12, 88, 88], x, 17);
        _line([88, 12, 12, 88], x, 17);
      case 'major_cross':
        _line([50, 28, 50, 100], x, 20);
        _tip(50, 22, -90, x, 25);
        _line([8, 62, 92, 62], x, 8);
      case 'side_right' || 'side_left':
        c.save();
        if (art == 'side_left') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        _line([42, 0, 42, 100], x, 18);
        _line([42, 50, 92, 50], x, 11);
        c.restore();
      case 'tee':
        _line([50, 100, 50, 34], x, 16);
        _line([4, 30, 96, 30], x, 18);
      case 'dead_end':
        _line([50, 100, 50, 30], x, 20);
        _line([22, 22, 78, 22], x == _white ? _red : x, 18);
      case 'merge_right':
        _line([44, 100, 44, 26], x, 14);
        _tip(44, 18, -90, x, 22);
        _line([86, 92, 86, 78, 48, 46], x, 11);
      case 'narrow' || 'narrow_right' || 'narrow_left':
        c.save();
        if (art == 'narrow_left') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        _line(art == 'narrow' ? [22, 100, 22, 72, 38, 40, 38, 4] : [30, 100, 30, 4], x, 12);
        _line([80, 100, 80, 72, art == 'narrow' ? 62 : 58, 40, art == 'narrow' ? 62 : 58, 4], x, 12);
        c.restore();
      case 'two_way':
        _line([30, 4, 30, 66], x, 13);
        _tip(30, 76, 90, x, 20);
        _line([72, 96, 72, 34], x, 13);
        _tip(72, 24, -90, x, 20);
      case 'priority_us' || 'priority_them': // Dar yerde öncelik
        final mine = art == 'priority_us';
        final other = hole == _white ? _red : _red;
        _line([68, 98, 68, 34], mine ? x : x, mine ? 17 : 15);
        _tip(68, 24, -90, x, mine ? 26 : 22);
        if (mine) {
          _line([28, 4, 28, 66], other, 11);
          _tip(28, 76, 90, other, 18);
        } else {
          _line([28, 4, 28, 66], other, 11);
          _tip(28, 76, 90, other, 18);
        }
      case 'bump':
        _fill([0, 78, 26, 78, 34, 56, 50, 46, 66, 56, 74, 78, 100, 78, 100, 88, 0, 88], x);
      case 'uneven':
        c.drawPath(Path()
          ..moveTo(0, 80)
          ..quadraticBezierTo(26, 28, 50, 80)
          ..quadraticBezierTo(74, 28, 100, 80)
          ..lineTo(100, 90)
          ..lineTo(0, 90)
          ..close(), _p(x));
      case 'arch': // Kambur köprü
        c.drawPath(Path()
          ..moveTo(0, 78)
          ..quadraticBezierTo(50, 8, 100, 78)
          ..lineTo(100, 92)
          ..lineTo(74, 92)
          ..arcToPoint(const Offset(26, 92), radius: const Radius.circular(26), clockwise: false)
          ..lineTo(0, 92)
          ..close(), _p(x));
      case 'dip':
        c.drawPath(Path()
          ..moveTo(0, 50)
          ..lineTo(24, 50)
          ..quadraticBezierTo(50, 96, 76, 50)
          ..lineTo(100, 50)
          ..lineTo(100, 88)
          ..lineTo(0, 88)
          ..close(), _p(x));
      case 'slippery':
        c.save();
        c.translate(52, 28);
        c.rotate(.22);
        _car(x, const Rect.fromLTWH(-24, -28, 48, 52), hole);
        c.restore();
        for (final d in const [22.0, 54.0]) {
          c.drawPath(Path()
            ..moveTo(d + 12, 56)
            ..cubicTo(d - 14, 68, d + 34, 80, d + 6, 100), _s(x, 7));
        }
      case 'steep_down' || 'steep_up':
        c.save();
        if (art == 'steep_up') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        _fill([0, 40, 100, 92, 0, 92], x);
        c.restore();
        if (text.isNotEmpty) _text(text, art == 'steep_up' ? const Rect.fromLTWH(0, 28, 56, 24) : const Rect.fromLTWH(44, 28, 56, 24), x);
      case 'lights':
        _bar(const Rect.fromLTWH(30, 0, 40, 100), _ink, 8);
        _disc(const Offset(50, 18), 13, const Color(0xFFE02020));
        _disc(const Offset(50, 50), 13, const Color(0xFFFFB400));
        _disc(const Offset(50, 82), 13, const Color(0xFF12A150));
      case 'wind':
        _line([20, 100, 20, 8], x, 7);
        _fill([22, 8, 96, 22, 96, 38, 22, 46], x);
        for (final d in const [42.0, 66.0]) {
          _line([d, 13, d, 42], hole, 8);
        }
      case 'rocks' || 'rocks_left':
        c.save();
        if (art == 'rocks_left') {
          c.translate(100, 0);
          c.scale(-1, 1);
        }
        _fill([100, 0, 100, 100, 46, 100, 56, 78, 70, 66, 74, 40, 88, 26, 92, 0], x);
        for (final (a, b, k) in const [(54.0, 34.0, 8.0), (36.0, 58.0, 9.0), (18.0, 88.0, 10.0), (52.0, 62.0, 6.0)]) {
          _fill([a - k, b, a, b - k, a + k, b - k * .2, a + k * .6, b + k, a - k * .6, b + k * .8], x);
        }
        c.restore();
      case 'loose':
        c.save();
        c.translate(-8, 22);
        _car(x, const Rect.fromLTWH(4, 0, 58, 62), hole);
        c.restore();
        for (final (a, b, k) in const [(66.0, 70.0, 6.0), (80.0, 52.0, 7.0), (92.0, 74.0, 6.0), (74.0, 32.0, 5.0), (94.0, 34.0, 5.0)]) {
          _fill([a - k, b, a, b - k, a + k, b, a, b + k], x);
        }
      case 'gate':
        for (final y in const [22.0, 46.0, 70.0]) {
          _line([0, y, 100, y], x, 7);
        }
        for (final a in const [8.0, 29.0, 50.0, 71.0, 92.0]) {
          _line([a, 6, a, 96], x, 8);
        }
      case 'steam':
        _bar(const Rect.fromLTWH(8, 40, 60, 28), x, 3);
        _bar(const Rect.fromLTWH(60, 18, 34, 50), x, 3);
        _bar(const Rect.fromLTWH(68, 26, 18, 16), hole, 2);
        _fill([16, 40, 12, 20, 34, 20, 30, 40], x);
        for (final (a, k) in const [(20.0, 11.0), (46.0, 11.0), (78.0, 15.0)]) {
          _disc(Offset(a, 84 - (k - 11)), k, x);
        }
        for (final (a, b, k) in const [(26.0, 8.0, 7.0), (42.0, 2.0, 8.0)]) {
          _disc(Offset(a, b), k, x);
        }
      case 'roadwork':
        _disc(const Offset(40, 14), 11, x);
        _line([40, 26, 34, 54, 18, 98], x, 13);
        _line([34, 54, 54, 70, 56, 98], x, 13);
        _line([40, 32, 60, 52], x, 9);
        _line([30, 34, 74, 82], x, 5);
        _fill([64, 96, 80, 70, 100, 96], x);
      case 'children':
        _icon(Icons.directions_walk_rounded, const Rect.fromLTWH(-8, 0, 72, 96), x);
        _icon(Icons.directions_walk_rounded, const Rect.fromLTWH(46, 26, 56, 72), x);
      case 'ped_zebra':
        _icon(Icons.directions_walk_rounded, const Rect.fromLTWH(12, -8, 76, 86), x);
        for (final a in const [2.0, 24.0, 46.0, 68.0]) {
          _fill([a + 6, 78, a + 20, 78, a + 16, 100, a, 100], x);
        }
      case 'crossing_sign': // Mavi karede beyaz üçgen ve yaya
        _fill([50, -4, 104, 100, -4, 100], _white);
        _icon(Icons.directions_walk_rounded, const Rect.fromLTWH(22, 34, 56, 64), _ink);
      case 'deer':
        c.drawPath(Path()
          ..moveTo(4, 60)
          ..lineTo(18, 46)
          ..lineTo(56, 42)
          ..lineTo(68, 26)
          ..lineTo(64, 16)
          ..lineTo(74, 18)
          ..lineTo(92, 30)
          ..lineTo(88, 36)
          ..lineTo(78, 34)
          ..lineTo(70, 58)
          ..lineTo(96, 66)
          ..lineTo(86, 84)
          ..lineTo(80, 82)
          ..lineTo(84, 72)
          ..lineTo(56, 64)
          ..lineTo(30, 66)
          ..lineTo(12, 80)
          ..lineTo(14, 98)
          ..lineTo(6, 98)
          ..lineTo(4, 78)
          ..lineTo(14, 62)
          ..close(), _p(x));
        _line([68, 18, 60, 6, 52, 8], x, 4);
        _line([72, 18, 74, 2, 66, -4], x, 4);
        _line([74, 6, 84, 0], x, 4);
      case 'cow':
        _bar(const Rect.fromLTWH(14, 34, 58, 32), x, 8);
        _fill([64, 34, 74, 20, 82, 22, 98, 36, 94, 46, 80, 48, 70, 56], x);
        _line([74, 22, 68, 12], x, 4);
        _line([80, 22, 84, 12], x, 4);
        for (final a in const [20.0, 32.0, 56.0, 66.0]) {
          _line([a, 60, a, 94], x, 7);
        }
        _line([15, 40, 6, 52, 8, 70], x, 4);
      case 'car':
        _car(x, const Rect.fromLTWH(6, 14, 88, 76), hole);
      case 'overtake': // solda geçen kırmızı araç
        _car(_red, const Rect.fromLTWH(-4, 24, 50, 52), hole);
        _car(x, const Rect.fromLTWH(54, 24, 50, 52), hole);
      case 'overtake_grey':
        _car(x, const Rect.fromLTWH(-4, 24, 50, 52), hole);
        _car(x, const Rect.fromLTWH(54, 24, 50, 52), hole);
      case 'overtake_gb': // Birleşik Krallık: geçen araç sağda
        _car(x, const Rect.fromLTWH(-4, 24, 50, 52), hole);
        _car(_red, const Rect.fromLTWH(54, 24, 50, 52), hole);
      case 'overtake_truck':
        _lorry(_red, const Rect.fromLTWH(-4, 14, 52, 68), hole);
        _car(x, const Rect.fromLTWH(56, 30, 48, 50), hole);
      case 'lorry':
        _lorry(x, const Rect.fromLTWH(12, 6, 76, 88), hole);
      case 'moto_car':
        _icon(Icons.two_wheeler_rounded, const Rect.fromLTWH(14, -14, 72, 60), x);
        _car(x, const Rect.fromLTWH(18, 46, 64, 54), hole);
      case 'gap': // Araç arası uzaklık
        _car(x, const Rect.fromLTWH(-6, 34, 36, 36), hole);
        _car(x, const Rect.fromLTWH(70, 34, 36, 36), hole);
        _measureBar(text, x);
      case 'trailer':
        _bar(const Rect.fromLTWH(24, 22, 72, 42), x, 4);
        _line([24, 58, 0, 58], x, 7);
        _disc(const Offset(60, 76), 14, x);
        _disc(const Offset(60, 76), 6, hole);
      case 'width':
        _measure(text, true, x, false);
      case 'height':
        _measure(text, false, x, true);
      case 'length':
        _bar(const Rect.fromLTWH(10, 6, 80, 32), x, 4);
        _disc(const Offset(28, 44), 8, x);
        _disc(const Offset(74, 44), 8, x);
        _line([6, 66, 94, 66], x, 5);
        _tip(10, 66, 180, x, 11);
        _tip(90, 66, 0, x, 11);
        _text(text, const Rect.fromLTWH(20, 76, 60, 22), x);
      case 'axle':
        _text(text, const Rect.fromLTWH(12, 2, 76, 42), x);
        _line([16, 76, 84, 76], x, 7);
        _bar(const Rect.fromLTWH(4, 58, 18, 36), x, 4);
        _bar(const Rect.fromLTWH(78, 58, 18, 36), x, 4);
      case 'motorway':
        _fill([24, 100, 40, 10, 46, 10, 40, 100], x);
        _fill([76, 100, 60, 10, 54, 10, 60, 100], x);
        _fill([8, 100, 34, 10, 38, 10, 20, 100], x);
        _fill([92, 100, 66, 10, 62, 10, 80, 100], x);
        _bar(const Rect.fromLTWH(10, 30, 80, 10), x, 1);
      case 'city':
        for (final (a, y, w) in const [(2.0, 46.0, 24.0), (28.0, 22.0, 20.0), (50.0, 38.0, 22.0), (74.0, 54.0, 24.0)]) {
          _bar(Rect.fromLTWH(a, y, w, 92 - y), x, 1);
        }
        _fill([28, 22, 38, 2, 48, 22], x);
        _fill([0, 46, 14, 32, 28, 46], x);
      case 'homezone':
        _fill([56, 44, 76, 26, 96, 44], x);
        _bar(const Rect.fromLTWH(60, 44, 32, 30), x, 1);
        _icon(Icons.directions_walk_rounded, const Rect.fromLTWH(-6, 4, 46, 66), x);
        _icon(Icons.sports_soccer_rounded, const Rect.fromLTWH(34, 48, 24, 26), x);
        _car(x, const Rect.fromLTWH(26, 76, 26, 22), hole);
        _line([0, 100, 100, 100], x, 4);
      case 'tunnel':
        c.drawPath(Path()
          ..moveTo(2, 96)
          ..lineTo(2, 52)
          ..arcToPoint(const Offset(98, 52), radius: const Radius.circular(48))
          ..lineTo(98, 96)
          ..close(), _p(x));
        c.drawPath(Path()
          ..moveTo(20, 96)
          ..lineTo(20, 56)
          ..arcToPoint(const Offset(80, 56), radius: const Radius.circular(30))
          ..lineTo(80, 96)
          ..close(), _p(hole));
        _fill([34, 96, 46, 50, 54, 50, 66, 96], x);
        _line([50, 90, 50, 58], hole, 4);
      case 'quay':
        _bar(const Rect.fromLTWH(0, 40, 50, 60), x, 2);
        c.save();
        c.translate(62, 28);
        c.rotate(.6);
        _car(x, const Rect.fromLTWH(-22, -26, 46, 46), hole);
        c.restore();
        for (final y in const [78.0, 94.0]) {
          c.drawPath(Path()
            ..moveTo(54, y)
            ..quadraticBezierTo(64, y - 10, 74, y)
            ..quadraticBezierTo(84, y + 10, 98, y - 2), _s(x, 5));
        }
      case 'drawbridge':
        _bar(const Rect.fromLTWH(0, 66, 22, 30), x, 1);
        _bar(const Rect.fromLTWH(78, 66, 22, 30), x, 1);
        _line([20, 68, 48, 26], x, 9);
        _line([80, 68, 52, 26], x, 9);
        c.drawPath(Path()
          ..moveTo(24, 92)
          ..quadraticBezierTo(37, 82, 50, 92)
          ..quadraticBezierTo(63, 102, 76, 92), _s(x, 5));
      case 'queue':
        for (final (i, k) in const [30.0, 38.0, 48.0].indexed) {
          final y = const [0.0, 22.0, 48.0][i];
          _car(x, Rect.fromLTWH(50 - k / 2 + (i - 1) * 3, y, k, k), hole);
          _line([50 - k / 2, y + k, 50 + k / 2, y + k], hole, 3);
        }
      case 'fog':
        for (final (i, y) in const [18.0, 38.0, 58.0, 78.0].indexed) {
          _line([i.isEven ? 0 : 14, y, i.isEven ? 86 : 100, y], x, 9, StrokeCap.round);
        }
      case 'excl':
        _fill([38, 0, 62, 0, 56, 68, 44, 68], x);
        _disc(const Offset(50, 88), 10, x);
      case 'first_aid':
        _bar(const Rect.fromLTWH(10, 10, 80, 80), _white, 2);
        _line([50, 20, 50, 80], _red, 20);
        _line([20, 50, 80, 50], _red, 20);
      case 'disc':
        c.drawCircle(const Offset(50, 50), 44, _s(x, 7));
        _line([50, 50, 50, 20], x, 7, StrokeCap.round);
        _line([50, 50, 72, 62], x, 7, StrokeCap.round);
      case 'lane_end':
        _line([26, 100, 26, 14], x, 11);
        _tip(26, 10, -90, x, 17);
        _line([74, 100, 74, 76, 38, 48], x, 11);
      case 'divided': // Bölünmüş yol başlıyor
        c.drawPath(Path()
          ..addOval(const Rect.fromLTWH(42, 0, 16, 34)), _p(x));
        _line([24, 6, 24, 62], x, 11);
        _tip(24, 74, 90, x, 17);
        _line([76, 98, 76, 42], x, 11);
        _tip(76, 30, -90, x, 17);
      case 'roundabout_warn':
        for (var i = 0; i < 3; i++) {
          c.save();
          c.translate(50, 54);
          c.rotate(i * 2 * math.pi / 3);
          c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 32), .5, -1.2, false, _s(x, 11));
          const a = .5 - 1.27;
          _tip(32 * math.cos(a), 32 * math.sin(a), a * 180 / math.pi - 90, x, 16);
          c.restore();
        }
      case 'roundabout_warn_cw':
        c.save();
        c.translate(100, 0);
        c.scale(-1, 1);
        _draw('roundabout_warn', text, x, hole);
        c.restore();
      case 'stop_ahead':
        c.save();
        c.translate(8, 8);
        c.scale(.84);
        _poly(_ngon(8, 49, math.pi / 8), _white);
        _poly(_ngon(8, 45, math.pi / 8), _red);
        c.restore();
      case 'yield_ahead':
        _round([const Offset(4, 12), const Offset(96, 12), const Offset(50, 92)], 5, _red);
        _round([const Offset(26, 25), const Offset(74, 25), const Offset(50, 67)], 2, _white);
      case 'hov':
        _fill([50, 2, 80, 50, 50, 98, 20, 50], x);
        _fill([50, 18, 70, 50, 50, 82, 30, 50], hole);
      default:
        _text(text.isEmpty ? '?' : text, const Rect.fromLTWH(0, 10, 100, 80), x);
    }
  }

  void _measureBar(String text, Color x) {
    _text(text, const Rect.fromLTWH(32, 14, 36, 24), x);
    _line([34, 56, 66, 56], x, 5);
    _tip(38, 56, 180, x, 9);
    _tip(62, 56, 0, x, 9);
  }
}
