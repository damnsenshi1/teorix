import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';


/// Metre cinsinden nokta ya da yön. x sağ, y yukarı, z oyuncuya doğru.
class V3 {
  const V3(this.x, this.y, this.z);
  final double x, y, z;
  static const zero = V3(0, 0, 0), up = V3(0, 1, 0);
  V3 operator +(V3 o) => V3(x + o.x, y + o.y, z + o.z);
  V3 operator -(V3 o) => V3(x - o.x, y - o.y, z - o.z);
  V3 operator *(double k) => V3(x * k, y * k, z * k);
  double dot(V3 o) => x * o.x + y * o.y + z * o.z;
  V3 cross(V3 o) => V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => sqrt(x * x + y * y + z * z);
  V3 get unit {
    final l = length;
    return l < 1e-9 ? up : this * (1 / l);
  }

  V3 withY(double v) => V3(x, v, z);
  static V3 lerp(V3 a, V3 b, double k) => a + (b - a) * k;
}

/// Üst üste dönüşler (top, sopa).
class Turn {
  const Turn(this.x, this.y, this.z);
  final V3 x, y, z;
  static const none = Turn(V3(1, 0, 0), V3(0, 1, 0), V3(0, 0, 1));

  /// [axis] çevresinde [a] radyan.
  static Turn about(V3 axis, double a) {
    final u = axis.unit;
    V3 r(V3 v) => v * cos(a) + u.cross(v) * sin(a) + u * (u.dot(v) * (1 - cos(a)));
    return Turn(r(none.x), r(none.y), r(none.z));
  }

  V3 call(V3 v) => x * v.x + y * v.y + z * v.z;
}

class Camera {
  const Camera(this.pos, this.at, {this.zoom = 1.9, this.middle = .42});
  final V3 pos, at;

  /// Odak uzaklığı / ekran genişliği.
  final double zoom;

  /// Bakılan noktanın ekrandaki yüksekliği (0 üst, 1 alt).
  final double middle;
  static Camera lerp(Camera a, Camera b, double k) => Camera(V3.lerp(a.pos, b.pos, k), V3.lerp(a.at, b.at, k), zoom: a.zoom + (b.zoom - a.zoom) * k, middle: a.middle + (b.middle - a.middle) * k);
}

/// Üçgenlerden oluşan cisim. Renk üçgen başınadır; yoksa çizerken verilir.
class Mesh {
  Mesh(this.points, this.normals, this.faces, [this.colors]);
  final List<V3> points, normals;
  final List<int> faces;
  final List<int>? colors;
}

/// Tuvale gerçek perspektif, ışık ve gölgeyle çizen küçük üç boyut motoru.
/// Her karede [begin], cisimler, sonra [flush].
class Scene {
  Scene() : _max = 26000;

  /// Yalnızca hesap için; çizim belleği ayırmaz.
  Scene.lens() : _max = 0;
  static const near = .12;

  /// Bu saydamlık değeriyle verilen renk ışık hesabına girmez: far, stop, lamba.
  static const glowing = 0xFE;
  late Canvas canvas;
  late Size size;
  late Camera camera;
  late V3 _r, _u, _f, _p;
  late double _foc, _cx, _cy;

  /// Sahnenin genel aydınlığı (gece sürüşünde düşürülür).
  double dim = 1;

  /// Işığın geldiği yön.
  static final light = const V3(.42, 1, .55).unit;
  static final _half = (light + const V3(0, .25, 1).unit).unit;

  /// 0 tam, 1 hafif, 2 en hafif. Telefon yetişemiyorsa oyun ekranı yükseltir.
  static int detail = 0;

  final int _max;
  late final _pos = Float32List(_max * 6), _outPos = Float32List(_max * 6);
  late final _col = Int32List(_max * 3), _outCol = Int32List(_max * 3);
  late final _key = Float32List(_max);
  final _bucket = Int32List(1025);
  int _n = 0;

  void begin(Canvas c, Size s, Camera cam) {
    canvas = c;
    size = s;
    camera = cam;
    _p = cam.pos;
    _f = (cam.at - cam.pos).unit;
    _r = _f.cross(V3.up).unit;
    _u = _r.cross(_f);
    _foc = cam.zoom * s.width;
    _cx = s.width / 2;
    _cy = s.height * cam.middle;
    _n = 0;
  }

  double depth(V3 v) => (v - _p).dot(_f);

  /// Kameranın önünde değilse null.
  Offset? project(V3 v) {
    final d = v - _p, z = d.dot(_f);
    return z < near ? null : Offset(_cx + _foc * d.dot(_r) / z, _cy - _foc * d.dot(_u) / z);
  }

  /// Bir metrenin o noktadaki piksel karşılığı.
  double scaleAt(V3 v) => _foc / max(near, depth(v));

  /// Ekran noktasından çıkan ışının [z] düzlemini kestiği yer.
  V3 pick(Offset o, double z) {
    final d = _f * _foc + _r * (o.dx - _cx) - _u * (o.dy - _cy);
    final k = d.z.abs() < 1e-6 ? 0.0 : (z - _p.z) / d.z;
    return _p + d * k;
  }

  // -------------------------------------------------------------- Düz yüzeyler

  final _clip = <V3>[];

  /// Dünyadaki çokgenin ekrandaki hâli; kameranın arkasına taşan kısmı kesilir.
  Path? polygon(List<V3> pts) {
    _clip.clear();
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length], da = depth(a), db = depth(b);
      if (da >= near) _clip.add(a);
      if ((da >= near) != (db >= near)) _clip.add(V3.lerp(a, b, (near * 1.01 - da) / (db - da)));
    }
    if (_clip.length < 3) return null;
    final p = Path();
    for (final (i, v) in _clip.indexed) {
      final o = project(v);
      if (o == null) continue;
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }

  void face(List<V3> pts, Paint paint) {
    final p = polygon(pts);
    if (p != null) canvas.drawPath(p, paint);
  }

  /// Yerde (y=0) duran dikdörtgen.
  void ground(double x0, double z0, double x1, double z1, Paint p, [double y = 0]) => face([V3(x0, y, z0), V3(x1, y, z0), V3(x1, y, z1), V3(x0, y, z1)], p);

  /// Yerde kalınlığı olan çizgi.
  void stripe(V3 a, V3 b, double w, Paint p) {
    final s = (b - a).cross(V3.up).unit * (w / 2);
    face([a - s, b - s, b + s, a + s], p);
  }

  void groundArc(V3 c, double r, double from, double to, double w, Paint p, {double squash = 1}) {
    final n = ((to - from).abs() * 11).round().clamp(16, 64);
    V3 at(double k, double rr) => V3(c.x + cos(from + (to - from) * k) * rr, c.y, c.z + sin(from + (to - from) * k) * rr * squash);
    face([for (var i = 0; i <= n; i++) at(i / n, r + w / 2), for (var i = n; i >= 0; i--) at(i / n, r - w / 2)], p);
  }

  static final _labels = <String, ui.Image>{};

  /// Yazı bir kez resme çevrilir. Yazıyı doğrudan perspektifle çizmek telefonun
  /// çizim motorunda dev dokular üretir ve uygulamayı çökertir.
  static ui.Image _label(String text, Color color) => _labels['$text${color.toARGB32()}'] ??= () {
        final p = TextPainter(text: TextSpan(text: text, style: TextStyle(fontFamily: 'Overpass', fontSize: 64, fontWeight: FontWeight.w900, height: 1, color: color)), textDirection: TextDirection.ltr)..layout();
        final r = ui.PictureRecorder();
        p.paint(Canvas(r), const Offset(2, 2));
        final pic = r.endRecording(), im = pic.toImageSync(p.width.ceil() + 4, p.height.ceil() + 4);
        pic.dispose();
        return im;
      }();

  /// Dünyadaki bir düzleme yazı. [ux] ve [uy] sağa ve yukarı bir metrenin yönü; en çok [w] x [h] metre yer kaplar.
  void label(String text, Color color, V3 center, V3 ux, V3 uy, double w, double h) {
    final im = _label(text, color), k = min(w / im.width, h / im.height), a = ux * (im.width * k / 2), b = uy * (im.height * k / 2);
    final p = [project(center - a + b), project(center + a + b), project(center + a - b), project(center - a - b)];
    if (p.contains(null)) return;
    final d = depth(center), x = ux * (k / d), y = uy * (-k / d), o = center - _p;
    // Derinliğe bölünür; ölçek gerçek ekran ölçeğinde kalır.
    List<double> col(V3 v) => [_cx * v.dot(_f) + _foc * v.dot(_r), _cy * v.dot(_f) - _foc * v.dot(_u), 0, v.dot(_f)];
    canvas.save();
    canvas.transform(Float64List.fromList([...col(x), ...col(y), 0, 0, 1, 0, ...col(o * (1 / d))]));
    canvas.drawImage(im, Offset(-im.width / 2, -im.height / 2), Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  // ------------------------------------------------------------------ Üçgenler

  static int shade(int c, V3 n, double shine, [double dim = 1]) {
    final key = max(0.0, n.dot(light)), sky = .5 + .5 * n.y;
    var k = (.34 + .2 * sky + .62 * key) * dim;
    var s = 0.0;
    if (shine > 0) {
      final h = max(0.0, n.dot(_half));
      s = pow(h, 26).toDouble() * shine * 255;
    }
    int f(int v) => (v * k + s).round().clamp(0, 255);
    return 0xFF000000 | f((c >> 16) & 255) << 16 | f((c >> 8) & 255) << 8 | f(c & 255);
  }

  void _tri(double ax, double ay, double bx, double by, double cx, double cy, int ca, int cb, int cc, double key) {
    if (_n >= _max) return;
    final i = _n * 6, j = _n * 3;
    _pos[i] = ax;
    _pos[i + 1] = ay;
    _pos[i + 2] = bx;
    _pos[i + 3] = by;
    _pos[i + 4] = cx;
    _pos[i + 5] = cy;
    _col[j] = ca;
    _col[j + 1] = cb;
    _col[j + 2] = cc;
    _key[_n++] = key;
  }

  final _sx = Float64List(9000), _sy = Float64List(9000), _sz = Float64List(9000);

  void mesh(Mesh m, V3 at, {Turn turn = Turn.none, double scale = 1, int color = 0xFFFFFFFF, double shine = 0, double bias = 0}) {
    final n = m.points.length;
    final lit = m.colors == null ? Int32List(n) : null;
    final normals = List<V3>.filled(n, V3.up);
    for (var i = 0; i < n; i++) {
      final d = turn(m.points[i]) * scale + at - _p, z = d.dot(_f);
      _sz[i] = z;
      if (z < near) continue;
      _sx[i] = _cx + _foc * d.dot(_r) / z;
      _sy[i] = _cy - _foc * d.dot(_u) / z;
      normals[i] = turn(m.normals[i]);
      if (lit != null) lit[i] = shade(color, normals[i], shine, dim);
    }
    for (var i = 0; i < m.faces.length; i += 3) {
      final a = m.faces[i], b = m.faces[i + 1], c = m.faces[i + 2];
      if (_sz[a] < near || _sz[b] < near || _sz[c] < near) continue;
      if ((_sx[b] - _sx[a]) * (_sy[c] - _sy[a]) - (_sy[b] - _sy[a]) * (_sx[c] - _sx[a]) >= 0) continue;
      final k = (_sz[a] + _sz[b] + _sz[c]) / 3 - bias;
      if (lit != null) {
        _tri(_sx[a], _sy[a], _sx[b], _sy[b], _sx[c], _sy[c], lit[a], lit[b], lit[c], k);
      } else {
        final base = m.colors![i ~/ 3];
        if (base >>> 24 == glowing) {
          final c0 = 0xFF000000 | base;
          _tri(_sx[a], _sy[a], _sx[b], _sy[b], _sx[c], _sy[c], c0, c0, c0, k);
          continue;
        }
        _tri(_sx[a], _sy[a], _sx[b], _sy[b], _sx[c], _sy[c], shade(base, normals[a], shine, dim), shade(base, normals[b], shine, dim), shade(base, normals[c], shine, dim), k);
      }
    }
  }

  static const _caps = [(-1.0, 0.0), (-.72, .7), (0.0, 1.0), (.0, 1.0), (.72, .7), (1.0, 0.0)];

  /// Uçları yuvarlak, incelip kalınlaşabilen parça: kol, bacak, gövde, direk.
  /// [side] verilirse kesit ovaldir: o yönde [ra]/[rb], dikinde [ta]/[tb].
  void limb(V3 a, V3 b, double ra, double rb, int color, {V3? side, double? ta, double? tb, double shine = 0, double bias = 0, int? seg}) {
    final mid = V3.lerp(a, b, .5), px = scaleAt(mid) * max(ra, rb);
    if (depth(mid) < near) return;
    final n = seg ?? (px > 26 ? 14 : px > 9 ? 10 : px > 4 ? 7 : 5);
    final d = (b - a).length < 1e-6 ? V3.up : (b - a).unit;
    var s = side ?? (d.y.abs() > .9 ? const V3(1, 0, 0) : V3.up.cross(d));
    s = (s - d * s.dot(d)).unit;
    final t = d.cross(s);
    // Parça bütün olarak sıralanır; birleşim yerleri yırtık görünmez.
    final n0 = _n, key = depth(mid) - bias, la = ta ?? ra, lb = tb ?? rb;
    final px0 = Float64List(6 * n), py0 = Float64List(6 * n), pz0 = Float64List(6 * n);
    final col = Int32List(6 * n);
    for (var k = 0; k < 6; k++) {
      final (h, w) = _caps[k];
      final first = k < 3, o = first ? a : b, r1 = first ? ra : rb, r2 = first ? la : lb;
      final along = d * (h * min(r1, r2));
      for (var i = 0; i < n; i++) {
        final q = i * 2 * pi / n, cs = cos(q), sn = sin(q);
        final v = o + along + s * (cs * r1 * w) + t * (sn * r2 * w) - _p, z = v.dot(_f), j = k * n + i;
        pz0[j] = z;
        if (z < near) {
          _n = n0;
          return;
        }
        px0[j] = _cx + _foc * v.dot(_r) / z;
        py0[j] = _cy - _foc * v.dot(_u) / z;
        col[j] = shade(color, (d * h + s * (cs * w / r1 * min(r1, r2)) + t * (sn * w / r2 * min(r1, r2))).unit, shine, dim);
      }
    }
    for (var k = 0; k < 5; k++) {
      for (var i = 0; i < n; i++) {
        final i2 = (i + 1) % n, p = k * n + i, q = k * n + i2, u = p + n, v = q + n;
        void add(int a, int b, int c) {
          if ((px0[b] - px0[a]) * (py0[c] - py0[a]) - (py0[b] - py0[a]) * (px0[c] - px0[a]) >= 0) return;
          _tri(px0[a], py0[a], px0[b], py0[b], px0[c], py0[c], col[a], col[b], col[c], key);
        }

        if (k > 0) add(p, q, v);
        if (k < 4) add(p, v, u);
      }
    }
  }

  void ball(V3 c, double r, int color, {double shine = 0, double bias = 0}) => limb(c, c, r, r, color, shine: shine, bias: bias);

  /// Kutu; [u], [v], [w] yarı kenarlar.
  void box(V3 c, V3 u, V3 v, V3 w, int color, {double bias = 0}) {
    void side(V3 n, V3 a, V3 b) {
      final m = c + n, k = shade(color, n.unit, 0, dim);
      if ((m - _p).dot(n) >= 0) return;
      quad(m - a - b, m + a - b, m + a + b, m - a + b, k, bias: bias);
    }

    side(u, v, w);
    side(u * -1, v, w);
    side(v, u, w);
    side(v * -1, u, w);
    side(w, u, v);
    side(w * -1, u, v);
  }

  /// Işıksız, iki yüzü de görünen dörtgen.
  void quad(V3 a, V3 b, V3 c, V3 d, int color, {double bias = 0}) {
    final p = [project(a), project(b), project(c), project(d)];
    if (p.contains(null)) return;
    final k = (depth(a) + depth(b) + depth(c) + depth(d)) / 4 - bias;
    _tri(p[0]!.dx, p[0]!.dy, p[1]!.dx, p[1]!.dy, p[2]!.dx, p[2]!.dy, color, color, color, k);
    _tri(p[0]!.dx, p[0]!.dy, p[2]!.dx, p[2]!.dy, p[3]!.dx, p[3]!.dy, color, color, color, k);
  }

  /// Ekrana dönük küçük dörtgen (seyirci, konfeti). Boyutlar metre.
  void card(V3 at, double w, double h, int color, {double tilt = 0}) {
    final d = at - _p, z = d.dot(_f);
    if (z < near) return;
    final x = _cx + _foc * d.dot(_r) / z, y = _cy - _foc * d.dot(_u) / z, k = _foc / z / 2;
    if (x < -30 || x > size.width + 30 || y < -30 || y > size.height + 30) return;
    final c = cos(tilt), s = sin(tilt), a = w * k, b = h * k;
    final ax = -a * c - b * s, ay = -a * s + b * c, bx = a * c - b * s, by = a * s + b * c;
    _tri(x + ax, y + ay, x + bx, y + by, x - ax, y - ay, color, color, color, z);
    _tri(x + ax, y + ay, x - ax, y - ay, x - bx, y - by, color, color, color, z);
  }

  /// Ekrana dönük yuvarlak (seyirci başı).
  void dot(V3 at, double w, double h, int color) {
    final d = at - _p, z = d.dot(_f);
    if (z < near) return;
    final x = _cx + _foc * d.dot(_r) / z, y = _cy - _foc * d.dot(_u) / z, a = w * _foc / z / 2, b = h * _foc / z / 2;
    if (x < -30 || x > size.width + 30 || y < -30 || y > size.height + 30) return;
    for (var i = 1; i < 5; i++) {
      _tri(x + a, y, x + a * _hex[i].$1, y + b * _hex[i].$2, x + a * _hex[i + 1].$1, y + b * _hex[i + 1].$2, color, color, color, z);
    }
  }

  static const _hex = [(1.0, 0.0), (.5, .87), (-.5, .87), (-1.0, 0.0), (-.5, -.87), (.5, -.87)];

  /// Biriken üçgenleri uzaktan yakına çizer.
  void flush({bool sort = true}) {
    if (_n == 0) return;
    var pos = _pos, col = _col;
    if (sort) {
      var lo = double.infinity, hi = -double.infinity;
      for (var i = 0; i < _n; i++) {
        lo = min(lo, _key[i]);
        hi = max(hi, _key[i]);
      }
      // Yakındakiler daha ince ayrılsın diye derinliğin tersine göre dilimlenir.
      final a = 1 / max(near, hi), b = 1 / max(near, lo), k = 1023 / max(1e-9, b - a);
      _bucket.fillRange(0, 1025, 0);
      int slot(int i) => ((1 / max(near, _key[i]) - a) * k).toInt().clamp(0, 1023);
      for (var i = 0; i < _n; i++) {
        _bucket[slot(i) + 1]++;
      }
      for (var i = 1; i < 1025; i++) {
        _bucket[i] += _bucket[i - 1];
      }
      for (var i = 0; i < _n; i++) {
        final t = _bucket[slot(i)]++;
        for (var j = 0; j < 6; j++) {
          _outPos[t * 6 + j] = _pos[i * 6 + j];
        }
        for (var j = 0; j < 3; j++) {
          _outCol[t * 3 + j] = _col[i * 3 + j];
        }
      }
      pos = _outPos;
      col = _outCol;
    }
    final v = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.sublistView(pos, 0, _n * 6), colors: Int32List.sublistView(col, 0, _n * 3));
    canvas.drawVertices(v, BlendMode.dst, Paint());
    v.dispose();
    _n = 0;
  }

  int get pending => _n;

  var _lines = Float32List(1 << 14);
  int _ln = 0;
  void segment(V3 a, V3 b) {
    final p = project(a), q = project(b);
    if (p != null && q != null) _push(p, q);
  }

  void _push(Offset p, Offset q) {
    if (_ln + 4 > _lines.length) _lines = Float32List(_lines.length * 2)..setAll(0, _lines);
    _lines[_ln++] = p.dx;
    _lines[_ln++] = p.dy;
    _lines[_ln++] = q.dx;
    _lines[_ln++] = q.dy;
  }

  /// Biriken çizgilerin hepsini tek seferde çizer; tek tek çizmek telefonu yorar.
  void drawSegments(Color color, double width) {
    if (_ln == 0) return;
    final n = _ln ~/ 4, out = Float32List(n * 12);
    for (var i = 0; i < n; i++) {
      final ax = _lines[i * 4], ay = _lines[i * 4 + 1], bx = _lines[i * 4 + 2], by = _lines[i * 4 + 3];
      final dx = bx - ax, dy = by - ay, l = max(1e-3, sqrt(dx * dx + dy * dy)), nx = -dy / l * width / 2, ny = dx / l * width / 2, j = i * 12;
      out[j] = out[j + 6] = ax + nx;
      out[j + 1] = out[j + 7] = ay + ny;
      out[j + 2] = bx + nx;
      out[j + 3] = by + ny;
      out[j + 4] = out[j + 8] = bx - nx;
      out[j + 5] = out[j + 9] = by - ny;
      out[j + 10] = ax - nx;
      out[j + 11] = ay - ny;
    }
    _raw(out, color);
    _ln = 0;
  }

  void _raw(Float32List pts, Color color) {
    final v = ui.Vertices.raw(ui.VertexMode.triangles, pts);
    canvas.drawVertices(v, BlendMode.src, Paint()..color = color);
    v.dispose();
  }

  // ------------------------------------------------------------------- Gölge

  // ------------------------------------------------------- Renk geçişleri
  // Geçişler köşe renkleriyle verilir; tam ekran degrade dolgusu telefona pahalıdır.

  void _tinted(List<double> pts, List<int> colors) {
    final v = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.fromList(pts), colors: Int32List.fromList(colors));
    canvas.drawVertices(v, BlendMode.dst, Paint());
    v.dispose();
  }

  /// Yukarıdan aşağı geçiş.
  void fade(Rect r, Color a, Color b) {
    final x = a.toARGB32(), y = b.toARGB32();
    _tinted([r.left, r.top, r.right, r.top, r.right, r.bottom, r.left, r.top, r.right, r.bottom, r.left, r.bottom], [x, x, y, x, y, y]);
  }

  /// Dünyadaki dörtgene köşe renkleriyle geçiş (far ışığı).
  void tint(List<V3> q, List<Color> c) {
    final p = [for (final v in q) project(v)];
    if (p.contains(null)) return;
    final k = [for (final x in c) x.toARGB32()];
    _tinted([for (final i in const [0, 1, 2, 0, 2, 3]) ...[p[i]!.dx, p[i]!.dy]], [for (final i in const [0, 1, 2, 0, 2, 3]) k[i]]);
  }

  /// Ortası parlak, kenarı sönük ışık.
  void glow(Offset c, double r, Color color) {
    final pts = <double>[], cs = <int>[], full = color.toARGB32(), mid = color.withValues(alpha: color.a * .32).toARGB32(), none = color.withValues(alpha: 0).toARGB32();
    const n = 14;
    for (var i = 0; i < n; i++) {
      final p = i * 2 * pi / n, q = (i + 1) * 2 * pi / n, a = Offset(cos(p), sin(p)), b = Offset(cos(q), sin(q)), h = r * .38;
      pts.addAll([c.dx, c.dy, c.dx + a.dx * h, c.dy + a.dy * h, c.dx + b.dx * h, c.dy + b.dy * h]);
      cs.addAll([full, mid, mid]);
      pts.addAll([c.dx + a.dx * h, c.dy + a.dy * h, c.dx + a.dx * r, c.dy + a.dy * r, c.dx + b.dx * r, c.dy + b.dy * r]);
      cs.addAll([mid, none, none]);
      pts.addAll([c.dx + a.dx * h, c.dy + a.dy * h, c.dx + b.dx * r, c.dy + b.dy * r, c.dx + b.dx * h, c.dy + b.dy * h]);
      cs.addAll([mid, none, mid]);
    }
    _tinted(pts, cs);
  }

  bool _shadowOpen = false;
  final _shade = <double>[];
  Color _shadeColor = grassShadow;

  /// Gölge rengi zemine göre opak verilir: üst üste binse de koyulaşmaz, ayrı katman gerekmez.
  static const grassShadow = Color(0xFF165C2E);
  void openShadows([Color color = grassShadow]) {
    _shadeColor = color;
    _shadowOpen = true;
    _shade.clear();
  }

  void _blob(double x, double y, double a, double b) {
    for (var i = 1; i < 7; i++) {
      final p = i * pi / 4, q = (i + 1) * pi / 4;
      _shade.addAll([x + a, y, x + a * cos(p), y + b * sin(p), x + a * cos(q), y + b * sin(q)]);
    }
  }

  V3 fall(V3 v) => V3(v.x - light.x / light.y * v.y, .005, v.z - light.z / light.y * v.y);

  /// Bir parçanın yere düşen gölgesi.
  void shadow(V3 a, V3 b, double r) {
    if (!_shadowOpen) return;
    final p = fall(a), q = fall(b), x = project(p), y = project(q);
    if (x == null || y == null) return;
    final w = max(.5, scaleAt(V3.lerp(p, q, .5)) * r * .75), d = y - x, l = max(1e-3, d.distance), nx = -d.dy / l * w, ny = d.dx / l * w;
    _shade.addAll([x.dx + nx, x.dy + ny, y.dx + nx, y.dy + ny, y.dx - nx, y.dy - ny, x.dx + nx, x.dy + ny, y.dx - nx, y.dy - ny, x.dx - nx, x.dy - ny]);
    _blob(x.dx, x.dy, w, w);
    _blob(y.dx, y.dy, w, w);
  }

  void ballShadow(V3 c, double r) {
    final p = fall(c), o = project(p);
    if (o == null) return;
    final k = scaleAt(p) * r;
_blob(o.dx, o.dy, k * 1.15, max(1, k * 1.15 * ((_p.y / max(1, depth(p))).clamp(.12, .8))));
  }

  void closeShadows() {
    if (_shade.isNotEmpty) _raw(Float32List.fromList(_shade), _shadeColor);
    _shade.clear();
    _shadowOpen = false;
  }
}

