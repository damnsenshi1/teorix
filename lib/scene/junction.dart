import 'dart:math';

/// "Kim önce geçer?" kavşağı. Kollar yukarıdan bakınca saatin tersine
/// numaralanır: 0 güney (kameranın yanı), 1 doğu, 2 kuzey, 3 batı.
/// Sağdan akan trafikte bir aracın sağındaki kol kendi kolunun bir sonrasıdır.
enum Move { straight, right, left }

enum Kind { car, bike, pedestrian, ambulance, tram }

enum Paint3 { red, blue, yellow, none }

/// Bir yol kullanıcısı. Yaya için [from] geçtiği kolun numarasıdır.
class Mover {
  const Mover(this.from, this.move, {this.kind = Kind.car, this.paint = Paint3.none});
  final int from;
  final Move move;
  final Kind kind;
  final Paint3 paint;

  int get exit => kind == Kind.pedestrian ? from : (from + const {Move.right: 1, Move.straight: 2, Move.left: 3}[move]!) % 4;
  bool get turning => kind != Kind.pedestrian && move != Move.straight;
  String get key => '${kind.name}${paint.index}$from${move.name}';
}

enum Control { none, giveWay, stop, allStop }

/// Neden önce geçtiği.
enum Why { emergency, sign, tram, right, oncoming, bike, pedestrian }

/// Ülkenin kavşak kuralları.
class RoadRules {
  const RoadRules({this.leftHand = false, this.tramFirst = false, this.equal = true, this.allStop = false, this.turnerUnclear = false});

  /// Trafik soldan akar (Birleşik Krallık).
  final bool leftHand;

  /// Levhasız kavşakta tramvay önce geçer (Hollanda, Türkiye).
  final bool tramFirst;

  /// Levhasız kavşakta sağdan gelen önce geçer. Birleşik Krallık'ta böyle bir kural yoktur.
  final bool equal;

  /// Her yönde DUR (Kaliforniya).
  final bool allStop;

  /// Dönen aracın sağdaki düz gidene göre sırası kitaplarda tek anlamlı değilse o sahneler sorulmaz.
  final bool turnerUnclear;

  static RoadRules of(String countryId) => switch (countryId) {
        'nl' => const RoadRules(tramFirst: true),
        'de' => const RoadRules(),
        'gb' => const RoadRules(leftHand: true, equal: false),
        'us_ca' => const RoadRules(allStop: true),
        _ => const RoadRules(tramFirst: true, turnerUnclear: true),
      };
}

class Junction {
  const Junction(this.rules, this.control, this.mainArm, this.movers);
  final RoadRules rules;
  final Control control;

  /// Ana yolun iki kolundan biri (0 ya da 1); levhasız kavşakta önemsizdir.
  final int mainArm;
  final List<Mover> movers;

  String get id => '${control.name}$mainArm-${movers.map((m) => m.key).join('-')}';

  bool minor(int arm) => (control == Control.giveWay || control == Control.stop) && arm % 2 != mainArm % 2;

  /// Soldan akan trafik aynadaki sağdan akan trafiktir.
  Mover _mirror(Mover m) => !rules.leftHand
      ? m
      : Mover((4 - m.from) % 4, switch (m.move) { Move.left => Move.right, Move.right => Move.left, _ => m.move }, kind: m.kind, paint: m.paint);

  /// İki yol kullanıcısının yolu kesişir mi?
  bool conflict(Mover x, Mover y) {
    final a = _mirror(x), b = _mirror(y);
    if (a.kind == Kind.pedestrian || b.kind == Kind.pedestrian) {
      if (a.kind == b.kind) return false;
      final p = a.kind == Kind.pedestrian ? a : b, v = a.kind == Kind.pedestrian ? b : a;
      return v.exit == p.from || v.from == p.from;
    }
    final d = (b.from - a.from + 4) % 4;
    if (d == 0) return (a.kind == Kind.bike) != (b.kind == Kind.bike) && (a.kind == Kind.bike ? b : a).move == Move.right;
    if (d == 2) {
      if (a.move == Move.left && b.move == Move.left) return false;
      return a.move == Move.left || b.move == Move.left;
    }
    final (left, right) = d == 1 ? (a, b) : (b, a);
    return switch (left.move) { Move.straight => true, Move.right => false, Move.left => right.move != Move.right };
  }

  /// [x], [y] için bekler mi? Bekliyorsa nedeni; yolları kesişmiyorsa null.
  Why? waits(Mover x, Mover y) {
    if (!conflict(x, y)) return null;
    if (y.kind == Kind.ambulance) return Why.emergency;
    if (x.kind == Kind.ambulance) return null;
    if (y.kind == Kind.pedestrian) return Why.pedestrian;
    if (x.kind == Kind.pedestrian) return null;
    final a = _mirror(x), b = _mirror(y);
    if (minor(x.from) != minor(y.from)) return minor(x.from) ? Why.sign : null;
    if (control == Control.none && rules.tramFirst && (a.kind == Kind.tram) != (b.kind == Kind.tram)) return b.kind == Kind.tram ? Why.tram : null;
    if (a.from == b.from) return b.kind == Kind.bike ? Why.bike : null;
    if ((a.from - b.from).abs() == 2) return a.move == Move.left ? Why.oncoming : null;
    return b.from == (a.from + 1) % 4 ? Why.right : null;
  }

  /// Şu an geçebilecekler: kalanlardan kimseyi beklemeyenler.
  List<Mover> ready([Set<Mover> gone = const {}]) => [
        for (final a in movers)
          if (!gone.contains(a) && movers.every((b) => a == b || gone.contains(b) || waits(a, b) == null)) a,
      ];

  /// Geçiş sırası; her basamakta birlikte geçebilenler. Kilitlenirse null.
  List<List<Mover>>? order() {
    final gone = <Mover>{}, out = <List<Mover>>[];
    while (gone.length < movers.length) {
      final now = ready(gone);
      if (now.isEmpty) return null;
      out.add(now);
      gone.addAll(now);
    }
    return out;
  }

  /// Cevabı tartışmasız mı?
  bool get clear {
    for (final a in movers) {
      for (final b in movers) {
        if (a == b) continue;
        // Yaya yalnız dönülen kolda sorulur; o koldan araç gelmez.
        if (a.kind == Kind.pedestrian && b.kind != Kind.pedestrian && (b.from == a.from || (b.exit == a.from && !b.turning))) return false;
        if (rules.turnerUnclear && waits(a, b) == Why.right && a.turning != b.turning) return false;
        if (a.from == b.from && a.kind == b.kind) return false;
      }
    }
    if (control == Control.none && !rules.equal && movers.any((a) => movers.any((b) => waits(a, b) == Why.right))) return false;
    // Ana yolda sağdan gelen kuralı işlemez; böyle bir çift levhayla çözülmüş olmalı.
    return order() != null;
  }

  // ───────── Yol çizgisi (metre) ─────────
  static const lane = 1.9, box = 4.6, far = 15.0;

  /// Aracın izlediği yol: x sağa, z kameraya doğru.
  List<Point<double>> path(Mover m) {
    final s = rules.leftHand ? -1.0 : 1.0;
    // Önce güneyden gelen gibi çizilir, sonra koluna göre döndürülür.
    final raw = <Point<double>>[];
    if (m.kind == Kind.pedestrian) {
      for (var i = 0; i <= 12; i++) {
        raw.add(Point(-6.2 + 12.4 * i / 12, box + 2.0));
      }
    } else {
      final off = m.kind == Kind.bike ? box - .75 : lane, x = s * off;
      raw.add(Point(x, far));
      raw.add(Point(x, box + 1));
      final m2 = _mirror(m).move;
      if (m2 == Move.straight) {
        raw.add(Point(x, -far - 6));
      } else {
        // Dönüş yayı: şeridin sonundan öbür yolun şeridinin başına.
        final near = m2 == Move.right, side = near ? s : -s, start = near ? box + 1.4 : box, exitZ = near ? off : -off, endX = side * start;
        for (var i = 0; i <= 14; i++) {
          final k = i / 14, a = k * pi / 2;
          // Uzun dönüş ortadan kesilir: karşıdan aynı yöne dönenler birbirinin önünden geçer.
          raw.add(near
              ? Point(x + (endX - x) * (1 - cos(a)), start + (exitZ - start) * sin(a))
              : Point((1 - k) * (1 - k) * x + 2 * k * (1 - k) * s + k * k * endX, (1 - k) * (1 - k) * start + 2 * k * (1 - k) + k * k * exitZ));
        }
        raw.add(Point(side * (far + 6), exitZ));
      }
    }
    // Kol k: güney kolu saatin tersine k çeyrek döner.
    Point<double> turn(Point<double> p) => switch (m.from) { 1 => Point(p.y, -p.x), 2 => Point(-p.x, -p.y), 3 => Point(-p.y, p.x), _ => p };
    return [for (final p in raw) turn(p)];
  }

  /// [k] kolunun sağ köşesindeki levha direği.
  Point<double> post(int k) {
    final s = rules.leftHand ? -1.0 : 1.0, p = Point(s * (box + 1.5), box + 1.9);
    return switch (k) { 1 => Point(p.y, -p.x), 2 => Point(-p.x, -p.y), 3 => Point(-p.y, p.x), _ => p };
  }
}

/// Soru bankası ve oyun için kavşaklar: her zaman aynı sırayla üretilir.
class JunctionCatalog {
  JunctionCatalog._();
  static final _cache = <String, List<Junction>>{};

  static List<Junction> all(String countryId) => _cache[countryId] ??= _build(RoadRules.of(countryId));

  static int _hash(String s) => s.codeUnits.fold(7, (h, c) => (h * 131 + c) & 0x3FFFFFFF);

  static List<Junction> _build(RoadRules r) {
    final out = <Junction>[];
    void add(Junction j) {
      if (j.clear) out.add(j);
    }

    final controls = [
      if (r.equal) (Control.none, 0),
      if (r.allStop) (Control.allStop, 0),
      for (final c in [Control.giveWay, Control.stop]) for (final m in [0, 1]) (c, m),
    ];
    const m = Move.values;
    for (final (c, main) in controls) {
      for (final red in m) {
        final me = Mover(0, red, paint: Paint3.red);
        for (var a = 1; a < 4; a++) {
          for (final blue in m) {
            final other = Mover(a, blue, paint: Paint3.blue);
            add(Junction(r, c, main, [me, other]));
            // Üç araç
            for (var b = a + 1; b < 4; b++) {
              for (final y in m) {
                add(Junction(r, c, main, [me, other, Mover(b, y, paint: Paint3.yellow)]));
              }
            }
            // Dönülen yolda yaya ya da yandaki bisikletli
            if (me.turning) {
              final walk = Mover(me.exit, Move.straight, kind: Kind.pedestrian);
              if (a != me.exit) add(Junction(r, c, main, [me, walk, other]));
            }
          }
          if (c != Control.stop) add(Junction(r, c, main, [me, Mover(a, Move.straight, kind: Kind.ambulance)]));
          if (c == Control.none && r.tramFirst) add(Junction(r, c, main, [me, Mover(a, Move.straight, kind: Kind.tram)]));
        }
        if (me.turning) add(Junction(r, c, main, [me, Mover(me.exit, Move.straight, kind: Kind.pedestrian)]));
        final near = r.leftHand ? Move.left : Move.right;
        if (red == near) add(Junction(r, c, main, [me, const Mover(0, Move.straight, kind: Kind.bike)]));
      }
    }
    // Aynı türden sahneler art arda gelmesin.
    out.sort((a, b) => _hash(a.id).compareTo(_hash(b.id)));
    return out;
  }

  /// Sahnenin öğrettiği kural: cevabı belirleyen neden.
  static Why? lesson(Junction j) {
    final first = j.ready();
    for (final w in Why.values) {
      if (j.movers.any((a) => first.any((b) => a != b && j.waits(a, b) == w))) return w;
    }
    return null;
  }

  /// [count] sahne; her kuraldan sırayla alınır, böylece hepsi görülür.
  static List<Junction> pick(String countryId, int count, {bool Function(Junction)? where, Random? random}) {
    final groups = <String, List<Junction>>{};
    for (final j in all(countryId)) {
      if (where != null && !where(j)) continue;
      (groups['${lesson(j)?.index ?? 9}${j.movers.length}'] ??= []).add(j);
    }
    final keys = groups.keys.toList()..sort();
    if (random != null) {
      for (final k in keys) {
        groups[k]!.shuffle(random);
      }
      keys.shuffle(random);
    }
    final out = <Junction>[];
    for (var i = 0; out.length < count; i++) {
      final before = out.length;
      for (final k in keys) {
        if (i < groups[k]!.length && out.length < count) out.add(groups[k]![i]);
      }
      if (out.length == before) break;
    }
    return out;
  }
}
