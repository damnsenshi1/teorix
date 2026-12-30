import 'dart:math';

import 'scene3d.dart';

/// TeoriX'in arabası. Burnu -z yönüne bakar, tekerlekler y=0'da durur.
class Car {
  Car._();
  static const wheelRadius = .34;

  static const _paint = 0xFFE3211C, _dark = 0xFF14181F, _glass = 0xFF1B2736, _seat = 0xFF0C1118;

  // z, yarı genişlik, alt, omuz, tavan, tavanın yarı genişliği
  static const _st = <List<double>>[
    [-2.16, .66, .34, .60, .61, .58],
    [-2.08, .80, .25, .70, .72, .70],
    [-1.78, .88, .20, .79, .82, .76],
    [-1.25, .905, .19, .87, .91, .78],
    [-.88, .915, .19, .91, .96, .78],
    [-.12, .92, .19, .945, 1.41, .60],
    [.35, .92, .19, .955, 1.455, .62],
    [.95, .915, .19, .97, 1.41, .60],
    [1.72, .90, .20, .99, 1.02, .70],
    [2.02, .86, .25, .97, .99, .70],
    [2.14, .74, .36, .86, .87, .60],
  ];

  static List<V3> _ring(List<double> s) {
    final z = s[0], w = s[1], y0 = s[2], belt = s[3], roof = s[4], rw = s[5], h = belt - y0;
    final right = [
      V3(w * .93, y0, z),
      V3(w * .995, y0 + h * .3, z),
      V3(w, y0 + h * .68, z),
      V3(w * .955, belt, z),
      V3(rw, roof, z),
      V3(0, roof + (roof - belt > .2 ? .045 : .03), z),
    ];
    return [...right, for (final v in right.reversed.skip(1)) V3(-v.x, v.y, v.z)];
  }

  static final Mesh body = () {
    final rings = [for (final s in _st) _ring(s)], n = rings.first.length;
    final normal = [for (final r in rings) List<V3>.filled(r.length, V3.zero)];
    V3 faceNormal(int i, int j) => (rings[i][j + 1] - rings[i][j]).cross(rings[i + 1][j] - rings[i][j]).unit;
    for (var i = 0; i < rings.length - 1; i++) {
      for (var j = 0; j < n - 1; j++) {
        final f = faceNormal(i, j);
        for (final (a, b) in [(i, j), (i, j + 1), (i + 1, j), (i + 1, j + 1)]) {
          normal[a][b] = normal[a][b] + f;
        }
      }
    }
    final pts = <V3>[], nor = <V3>[], faces = <int>[], cols = <int>[];
    void quad(List<V3> p, List<V3> nn, int c) {
      final o = pts.length;
      pts.addAll(p);
      nor.addAll(nn);
      faces.addAll([o, o + 1, o + 2, o, o + 2, o + 3]);
      cols.addAll([c, c]);
    }

    bool tall(int i) => _st[i][4] - _st[i][3] > .2;
    for (var i = 0; i < rings.length - 1; i++) {
      for (var j = 0; j < n - 1; j++) {
        final band = min(j, n - 2 - j), f = faceNormal(i, j);
        final cabin = tall(i) || tall(i + 1), slope = tall(i) != tall(i + 1);
        final glass = cabin && (band == 3 || (band == 4 && slope));
        final c = glass ? _glass : band == 0 ? _dark : _paint;
        V3 k(int a, int b) => glass ? f : (normal[a][b].unit + f * .35).unit;
        quad([rings[i][j], rings[i + 1][j], rings[i + 1][j + 1], rings[i][j + 1]], [k(i, j), k(i + 1, j), k(i + 1, j + 1), k(i, j + 1)], c);
      }
    }
    // Burun ve arka kapanışı.
    for (final (r, nz) in [(rings.first, -1.0), (rings.last, 1.0)]) {
      final m = V3(0, (r[0].y + r[5].y) / 2, r[0].z);
      for (var j = 0; j < n; j++) {
        final a = r[j], b = r[(j + 1) % n], o = pts.length, d = V3(0, .1, nz).unit;
        pts.addAll(nz > 0 ? [m, b, a] : [m, a, b]);
        nor.addAll([d, d, d]);
        faces.addAll([o, o + 1, o + 2]);
        cols.add(_paint);
      }
    }
    return _facing(Mesh(pts, nor, faces, cols));
  }();

  /// Başka renkte gövde; her renk bir kez üretilir.
  static final _painted = <int, Mesh>{};
  static Mesh _bodyIn(int color) => color == _paint ? body : _painted[color] ??= Mesh(body.points, body.normals, body.faces, [for (final c in body.colors!) c == _paint ? color : c]);
  static int _darker(int c) => 0xFF000000 | ((c >> 16 & 255) * .78).round() << 16 | ((c >> 8 & 255) * .78).round() << 8 | ((c & 255) * .78).round();

  /// Yüzlerin sırası normaliyle aynı yöne bakacak hâle getirilir.
  static Mesh _facing(Mesh m) {
    for (var i = 0; i < m.faces.length; i += 3) {
      final a = m.points[m.faces[i]], b = m.points[m.faces[i + 1]], c = m.points[m.faces[i + 2]];
      if ((b - a).cross(c - a).dot(m.normals[m.faces[i]]) < 0) {
        final t = m.faces[i + 1];
        m.faces[i + 1] = m.faces[i + 2];
        m.faces[i + 2] = t;
      }
    }
    return m;
  }

  static int _lamp(int c) => Scene.glowing << 24 | (c & 0xFFFFFF);

  /// Farlar, stoplar, plaka, çamurluk boşlukları, cam direkleri.
  static Mesh _details({required bool braking}) {
    final pts = <V3>[], nor = <V3>[], faces = <int>[], cols = <int>[];
    void poly(List<V3> p, V3 n, int c) {
      final o = pts.length;
      pts.addAll(p);
      nor.addAll([for (final _ in p) n]);
      for (var i = 1; i < p.length - 1; i++) {
        faces.addAll([o, o + i, o + i + 1]);
        cols.add(c);
      }
    }

    for (final s in [-1.0, 1.0]) {
      for (final z in [-1.36, 1.38]) {
        // Tekerlek boşluğu
        poly([for (var i = 0; i <= 12; i++) V3(s * .926, max(.19, .34 + sin(pi * i / 12) * .43), z + cos(pi * i / 12) * .43)], V3(s, 0, 0), 0xFF07090D);
      }
      // Kapı çizgisi ve kolu
      poly([V3(s * .93, .34, .14), V3(s * .93, .34, .16), V3(s * .895, .93, .16), V3(s * .895, .93, .14)], V3(s, 0, 0), 0xFF8E1210);
      poly([V3(s * .925, .80, .24), V3(s * .925, .80, .42), V3(s * .92, .835, .42), V3(s * .92, .835, .24)], V3(s, 0, 0), 0xFFB9C2CF);
      // Orta direk
      poly([V3(s * .89, .95, .10), V3(s * .89, .95, .20), V3(s * .625, 1.43, .20), V3(s * .625, 1.43, .13)], V3(s, .5, 0), 0xFFB31713);
      // Farlar
      poly([V3(s * .42, .60, -2.135), V3(s * .79, .63, -2.075), V3(s * .78, .72, -2.06), V3(s * .46, .67, -2.12)], const V3(0, 0, -1), _lamp(0xFFFFF6DC));
      // Stoplar
      final red = _lamp(braking ? 0xFFFF3B2E : 0xFFD3140E);
      poly([V3(s * .36, .80, 2.115), V3(s * .80, .80, 2.075), V3(s * .82, .92, 2.05), V3(s * .36, .885, 2.105)], const V3(0, 0, 1), red);
    }
    // Ön ızgara, arka ışık şeridi, plakalar
    poly([const V3(-.56, .32, -2.145), const V3(.56, .32, -2.145), const V3(.58, .46, -2.15), const V3(-.58, .46, -2.15)], const V3(0, 0, -1), 0xFF0B0E13);
    poly([const V3(-.36, .845, 2.115), const V3(.36, .845, 2.115), const V3(.36, .87, 2.11), const V3(-.36, .87, 2.11)], const V3(0, 0, 1), _lamp(braking ? 0xFFFF3B2E : 0xFFB3120D));
    poly([const V3(-.70, .28, 2.13), const V3(.70, .28, 2.13), const V3(.74, .42, 2.14), const V3(-.74, .42, 2.14)], const V3(0, 0, 1), 0xFF0B0E13);
    poly([const V3(-.26, .55, 2.15), const V3(.26, .55, 2.15), const V3(.26, .67, 2.15), const V3(-.26, .67, 2.15)], const V3(0, 0, 1), 0xFFF2F4F7);
    poly([const V3(-.26, .50, -2.17), const V3(.26, .50, -2.17), const V3(.26, .59, -2.17), const V3(-.26, .59, -2.17)], const V3(0, 0, -1), 0xFFF2F4F7);
    // Koltuk başlıkları arka camdan görünür
    for (final x in [-.30, .30]) {
      poly([V3(x - .13, 1.06, 1.69), V3(x + .13, 1.06, 1.69), V3(x + .10, 1.20, 1.45), V3(x - .10, 1.20, 1.45)], const V3(0, .5, 1), _seat);
    }
    return _facing(Mesh(pts, nor, faces, cols));
  }

  static final Mesh _calm = _details(braking: false), _stop = _details(braking: true);

  static final Mesh _wheel = _tyre(.11), _wheelFace = _tyre(.028);

  static Mesh _tyre(double w) {
    const n = 18, r = wheelRadius;
    final pts = <V3>[], nor = <V3>[], faces = <int>[], cols = <int>[];
    void tri(List<V3> p, List<V3> nn, int c) {
      final o = pts.length;
      pts.addAll(p);
      nor.addAll(nn);
      faces.addAll([o, o + 1, o + 2]);
      cols.add(c);
    }

    V3 at(double x, double rr, double a) => V3(x, sin(a) * rr, cos(a) * rr);
    for (var i = 0; i < n; i++) {
      final a = i * 2 * pi / n, b = (i + 1) * 2 * pi / n, na = at(0, 1, a), nb = at(0, 1, b);
      tri([at(-w, r, a), at(w, r, a), at(w, r, b)], [na, na, nb], 0xFF1A1E25);
      tri([at(-w, r, a), at(w, r, b), at(-w, r, b)], [na, nb, nb], 0xFF1A1E25);
      for (final s in [-1.0, 1.0]) {
        final d = V3(s, 0, 0);
        // Lastik yanağı, jant, göbek
        tri([at(s * w, r, a), at(s * w, r, b), at(s * w, .235, b)], [d, d, d], 0xFF12151B);
        tri([at(s * w, r, a), at(s * w, .235, b), at(s * w, .235, a)], [d, d, d], 0xFF12151B);
        final spoke = i % 3 != 2;
        tri([at(s * (w + .004), .235, a), at(s * (w + .004), .235, b), V3(s * (w + .012), 0, 0)], [d, d, d], spoke ? 0xFFC9D1DC : 0xFF252B35);
      }
    }
    return _facing(Mesh(pts, nor, faces, cols));
  }

  /// [heading] arabanın yönü, [spin] tekerlek dönüşü (radyan). Gövde, ayrıntılar
  /// ve tekerlekler ayrı katmanlardır; üst üste binen yüzler yırtılmaz.
  static void draw(Scene s, V3 at, {double heading = 0, double spin = 0, bool braking = false, double lean = 0, int color = _paint}) {
    final h = Turn.about(V3.up, heading), l = lean == 0 ? h : _then(h, Turn.about(const V3(1, 0, 0), lean));
    final roll = _then(h, Turn.about(const V3(1, 0, 0), -spin));
    void wheels(double side, [bool face = false]) {
      for (final z in [-1.36, 1.38]) {
        s.mesh(face ? _wheelFace : _wheel, at + h(V3(side * (face ? .912 : .83), wheelRadius, z)), turn: roll);
      }
    }

    void mirror(double side) {
      final c = at + l(V3(side * 1.01, 1.03, -.62));
      s.box(c, l(const V3(.085, 0, 0)), l(const V3(0, .055, 0)), l(const V3(0, 0, .035)), color == _paint ? 0xFFB31713 : _darker(color));
    }

    // Kameranın gördüğü yan.
    final near = h(const V3(1, 0, 0)).dot(s.camera.pos - at) > 0 ? 1.0 : -1.0;
    s.flush();
    wheels(-near);
    wheels(near);
    mirror(-near);
    s.flush();
    s.mesh(_bodyIn(color), at, turn: l, shine: .55);
    s.flush();
    s.mesh(braking ? _stop : _calm, at, turn: l);
    s.flush(sort: false);
    wheels(near, true);
    mirror(near);
    s.flush();
  }

  static Turn _then(Turn a, Turn b) => Turn(a(b.x), a(b.y), a(b.z));

  /// Dünyadaki far noktası; [side] -1 sol, 1 sağ.
  static V3 lamp(V3 at, double heading, double side) => at + Turn.about(V3.up, heading)(V3(side * .62, .66, -2.12));
  static V3 tail(V3 at, double heading, double side) => at + Turn.about(V3.up, heading)(V3(side * .6, .86, 2.1));
}
