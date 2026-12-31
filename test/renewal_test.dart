import 'package:flutter_test/flutter_test.dart';
import 'package:teorix/services/billing/renewal_checker.dart';

void main() {
  const plus = OwnedPurchase(productId: 'teorix_plus', token: 'plus-token');
  const pro = OwnedPurchase(productId: 'teorix_pro', token: 'pro-token');
  late List<OwnedPurchase> owned;
  late List<String> asked;
  late DateTime now;
  late bool granted, offline;

  RenewalChecker checker() => RenewalChecker(
        now: () => now,
        queryOwned: () async => owned,
        verify: (p) async {
          if (offline) throw Exception('ağ yok');
          asked.add(p.token);
          return granted;
        },
      );
  Future<bool> run(RenewalChecker c, {String id = 'ben', bool plus = false, bool pro = false}) => c.run(accountId: id, plus: plus, pro: pro, plusId: 'teorix_plus');

  setUp(() {
    owned = [plus, pro];
    asked = [];
    now = DateTime(2027);
    granted = true;
    offline = false;
  });

  test('yenilenen abonelik sunucuya sorulur, Plus yeniden sorulmaz', () async {
    expect(await run(checker(), plus: true), isTrue);
    expect(asked, ['pro-token']);
  });

  test('her şey açıkken sunucuya hiç gidilmez', () async {
    expect(await run(checker(), plus: true, pro: true), isFalse);
    expect(asked, isEmpty);
  });

  test('Google sahip değil derse bir şey açılmaz', () async {
    owned = [];
    expect(await run(checker()), isFalse);
    expect(asked, isEmpty);
  });

  test('reddedilen satın alma yarım saatte bir sorulur, başka hesapta hemen', () async {
    granted = false;
    final c = checker();
    expect(await run(c, plus: true), isFalse);
    await run(c, plus: true);
    expect(asked, hasLength(1));
    await run(c, id: 'diger', plus: true);
    expect(asked, hasLength(2));
    now = now.add(const Duration(minutes: 31));
    await run(c, plus: true);
    expect(asked, hasLength(3));
  });

  test('ağ hatası sonraki açılışta yeniden denenir', () async {
    final c = checker();
    offline = true;
    expect(await run(c, plus: true), isFalse);
    offline = false;
    expect(await run(c, plus: true), isTrue);
  });
}
