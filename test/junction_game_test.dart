// "Kim önce geçer?": her ülkede çizilir, yanlış sıra neden yanlış olduğunu söyler.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teorix/core/theme.dart';
import 'package:teorix/scene/junction.dart';
import 'package:teorix/scene/junction_text.dart';
import 'package:teorix/screens/junction_game_screen.dart';
import 'package:teorix/services/app_settings_service.dart';
import 'package:teorix/services/fx.dart';
import 'package:teorix/widgets/junction_view.dart';

void main() {
  final goldens = Platform.environment.containsKey('TEORIX_GOLDENS');
  setUp(() => Fx.enabled = false);

  Future<void> fonts() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    final icons = root == null ? null : File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons != null && icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
    final f = FontLoader('Overpass');
    for (final n in const ['Regular', 'SemiBold', 'Bold']) {
      f.addFont(rootBundle.load('assets/fonts/Overpass-$n.ttf'));
    }
    await f.load();
  }

  for (final (country, locale, size) in const [('tr', 'tr', Size(393, 852)), ('de', 'de', Size(360, 640)), ('nl', 'nl', Size(852, 393)), ('gb', 'en', Size(412, 915)), ('us_ca', 'en', Size(800, 1180))]) {
    testWidgets('oyun $country', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AppSettingsService.instance.setCountry(country, resetLocaleToPrimary: false);
      await AppSettingsService.instance.setLocale(locale);
      await fonts();
      await tester.runAsync(() => rootBundle.loadString('assets/data/traffic_signs_${AppSettingsService.instance.country.assetSuffix}.json'));
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTeoriXTheme(), home: JunctionGameScreen(random: Random(4), rounds: 8)));
      Future<void> settle() async {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      final text = JunctionText(locale);
      final dealt = JunctionCatalog.pick(country, 8, random: Random(4));
      await settle();
      for (final (i, j) in dealt.indexed) {
        if (goldens && i < 4) await expectLater(find.byType(MaterialApp), matchesGoldenFile('/tmp/kavsak_${country}_$i.png'));
        final gone = <Mover>{};
        // İlk kavşakta önce yanlış dokunulur: kural yazılır, araç yerinde kalır.
        if (i == 0) {
          final wrong = j.movers.where((m) => text.blocked(j, m, gone) != null).firstOrNull;
          if (wrong != null) {
            await tester.tap(find.text(text.title(wrong)));
            await settle();
            await tester.scrollUntilVisible(find.text(text.blocked(j, wrong, gone)!), 60, scrollable: find.byType(Scrollable).last);
            expect(find.text(text.blocked(j, wrong, gone)!), findsOneWidget);
            if (goldens) await expectLater(find.byType(MaterialApp), matchesGoldenFile('/tmp/kavsak_${country}_yanlis.png'));
          }
        }
        for (final step in j.order()!) {
          for (final m in step) {
            await tester.scrollUntilVisible(find.text(text.title(m)), 60, scrollable: find.byType(Scrollable).last);
            await tester.ensureVisible(find.text(text.title(m)));
            await tester.pump();
            await tester.tap(find.text(text.title(m)));
            gone.add(m);
            await settle();
          }
        }
        expect(tester.takeException(), isNull, reason: '$country ${j.id}');
        final next = find.byType(FilledButton);
        await tester.scrollUntilVisible(next, 120, scrollable: find.byType(Scrollable).last);
        await tester.ensureVisible(next);
        await tester.pump();
        await tester.tap(next);
        await settle();
      }
      expect(find.textContaining('/ 8'), findsOneWidget);
      if (goldens) await expectLater(find.byType(MaterialApp), matchesGoldenFile('/tmp/kavsak_${country}_son.png'));
      await tester.pumpWidget(const SizedBox());
    });
  }

  test('sahnedeki araca dokunulduğu bulunur', () {
    const size = Size(360, 330);
    final j = JunctionCatalog.all('de').firstWhere((j) => j.movers.length == 3 && j.movers.every((m) => m.kind == Kind.car));
    final p = JunctionPainter(j, const {});
    final hits = <Mover?>{for (var x = 0.0; x < size.width; x += 10) for (var y = 0.0; y < size.height; y += 10) p.hit(Offset(x, y), size, const {})}..remove(null);
    expect(hits, j.movers.toSet());
    expect(p.hit(const Offset(180, 160), size, j.movers.toSet()), isNull);
  });
}
