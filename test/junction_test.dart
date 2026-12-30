import 'package:flutter_test/flutter_test.dart';
import 'package:teorix/models/country_profile.dart';
import 'package:teorix/scene/junction.dart';

void main() {
  const red = Paint3.red, blue = Paint3.blue;
  Junction j(String c, Control k, List<Mover> m, {int main = 0}) => Junction(RoadRules.of(c), k, main, m);
  Mover first(Junction x) => x.ready().single;

  test('eşit kavşak: sağdan gelen önce, sola dönen karşıdan geleni bekler', () {
    for (final c in ['de', 'nl', 'tr', CountryCatalog.california.id]) {
      final right = j(c, Control.none, const [Mover(0, Move.straight, paint: red), Mover(1, Move.straight, paint: blue)]);
      expect(first(right).paint, blue, reason: c);
      expect(right.waits(right.movers[0], right.movers[1]), Why.right);
      final left = j(c, Control.none, const [Mover(0, Move.straight, paint: red), Mover(3, Move.straight, paint: blue)]);
      expect(first(left).paint, red, reason: c);
      final turn = j(c, Control.none, const [Mover(0, Move.left, paint: red), Mover(2, Move.straight, paint: blue)]);
      expect(first(turn).paint, blue, reason: c);
      expect(turn.waits(turn.movers[0], turn.movers[1]), Why.oncoming);
      // Karşıdan sağa dönen de sola dönenden önce geçer.
      expect(first(j(c, Control.none, const [Mover(0, Move.left, paint: red), Mover(2, Move.right, paint: blue)])).paint, blue);
    }
  });

  test('ana yol levhası sağdan gelen kuralından üstündür', () {
    final x = j('de', Control.giveWay, const [Mover(0, Move.straight, paint: red), Mover(1, Move.straight, paint: blue)]);
    expect(first(x).paint, red);
    expect(x.waits(x.movers[1], x.movers[0]), Why.sign);
    expect(first(j('de', Control.giveWay, const [Mover(0, Move.straight, paint: red), Mover(1, Move.straight, paint: blue)], main: 1)).paint, blue);
  });

  test('soldan akan trafikte sağa dönen karşıdan geleni bekler', () {
    final gb = CountryCatalog.unitedKingdom.id;
    expect(RoadRules.of(gb).leftHand, isTrue);
    final right = j(gb, Control.giveWay, const [Mover(0, Move.right, paint: red), Mover(2, Move.straight, paint: blue)]);
    expect(first(right).paint, blue);
    // Sola dönüş yakın dönüştür, karşıdan gelenle kesişmez.
    expect(j(gb, Control.giveWay, const [Mover(0, Move.left, paint: red), Mover(2, Move.straight, paint: blue)]).ready().length, 2);
    // Levhasız kavşakta öncelik kuralı yoktur; sorulmaz.
    expect(JunctionCatalog.all(gb).every((x) => x.control != Control.none), isTrue);
  });

  test('yaya, bisikletli, tramvay ve ambulans', () {
    expect(first(j('de', Control.none, const [Mover(0, Move.right, paint: red), Mover(1, Move.straight, kind: Kind.pedestrian)])).kind, Kind.pedestrian);
    expect(first(j('nl', Control.none, const [Mover(0, Move.right, paint: red), Mover(0, Move.straight, kind: Kind.bike)])).kind, Kind.bike);
    expect(first(j('nl', Control.none, const [Mover(0, Move.straight, paint: red), Mover(3, Move.straight, kind: Kind.tram)])).kind, Kind.tram);
    // Almanya'da tramvay da sağdan gelen kuralına uyar.
    expect(first(j('de', Control.none, const [Mover(0, Move.straight, paint: red), Mover(3, Move.straight, kind: Kind.tram)])).paint, red);
    expect(first(j('tr', Control.giveWay, const [Mover(0, Move.straight, paint: red), Mover(3, Move.straight, kind: Kind.ambulance)])).kind, Kind.ambulance);
  });

  test('dört taraftan gelirse kilitlenir ve sorulmaz', () {
    final x = j('de', Control.none, const [Mover(0, Move.straight), Mover(1, Move.straight, paint: blue), Mover(2, Move.straight, paint: red), Mover(3, Move.straight, paint: Paint3.yellow)]);
    expect(x.order(), isNull);
    expect(x.clear, isFalse);
  });

  test('her ülkede yeterli, tartışmasız ve değişmeyen sahne var', () {
    for (final p in CountryCatalog.all) {
      final all = JunctionCatalog.all(p.id);
      expect(all.length, greaterThan(100), reason: p.id);
      expect(all.map((e) => e.id).toSet().length, all.length, reason: p.id);
      for (final x in all) {
        final order = x.order()!;
        expect(order.expand((e) => e).toSet(), x.movers.toSet());
        // Birlikte geçenlerin yolu kesişmez.
        for (final step in order) {
          for (final a in step) {
            for (final b in step) {
              expect(a == b || !x.conflict(a, b), isTrue, reason: x.id);
            }
          }
        }
        // İki kişi birbirini aynı anda beklemez; kesişen çiftte mutlaka biri bekler.
        for (final a in x.movers) {
          for (final b in x.movers) {
            if (a == b || !x.conflict(a, b)) continue;
            expect((x.waits(a, b) == null) != (x.waits(b, a) == null), isTrue, reason: x.id);
          }
        }
      }
      final picked = JunctionCatalog.pick(p.id, 40);
      expect(picked.length, 40);
      expect(picked.map(JunctionCatalog.lesson).toSet().length, greaterThanOrEqualTo(5), reason: p.id);
    }
  });

  test('çizilen yollar kural tablosuyla uyuşur', () {
    // Kesişir denen yollar gerçekten birbirine yaklaşır, kesişmez denenler yaklaşmaz.
    for (final id in ['de', CountryCatalog.unitedKingdom.id]) {
      final r = RoadRules.of(id);
      for (var a = 0; a < 4; a++) {
        for (final m in Move.values) {
          for (final n in Move.values) {
            final x = Junction(r, Control.none, 0, [Mover(0, m), Mover(a, n, paint: blue)]);
            if (a == 0) continue;
            List<(double, double)> dense(Mover v) {
              final p = x.path(v), out = <(double, double)>[];
              for (var i = 0; i + 1 < p.length; i++) {
                for (var k = 0; k < 40; k++) {
                  out.add((p[i].x + (p[i + 1].x - p[i].x) * k / 40, p[i].y + (p[i + 1].y - p[i].y) * k / 40));
                }
              }
              return out;
            }

            var near = double.infinity;
            for (final p in dense(x.movers[0])) {
              for (final q in dense(x.movers[1])) {
                final d = (p.$1 - q.$1) * (p.$1 - q.$1) + (p.$2 - q.$2) * (p.$2 - q.$2);
                if (d < near) near = d;
              }
            }
            expect(near < .5, x.conflict(x.movers[0], x.movers[1]), reason: '$id ${x.id} yakınlık $near');
          }
        }
      }
    }
  });
}
