import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:teorix/scene/scene3d.dart';
import 'package:teorix/screens/intro_screen.dart';
import 'package:teorix/screens/tour_screen.dart';
import 'package:teorix/services/app_settings_service.dart';

/// 3D sahneleri telefonun çizim motoruyla (Impeller) çizer. `--enable-impeller`
/// ile çalıştırılır; çıktıda "ImpellerValidation" geçerse sahne telefonu çökertir.
void main() {
  testWidgets('açılış ve tur telefon motorunda çizilir', timeout: const Timeout(Duration(minutes: 5)), (t) async => t.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await AppSettingsService.instance.initialize();
        const size = Size(393, 830);
        Future<int> frame(void Function(Canvas) draw) async {
          final w = Stopwatch()..start(), r = ui.PictureRecorder();
          draw(Canvas(r)..scale(2.75));
          final cost = w.elapsedMicroseconds, p = r.endRecording(), im = await p.toImage(1080, 2280);
          await im.toByteData();
          im.dispose();
          p.dispose();
          return cost;
        }

        final logo = await IntroScreen.loadLogo();
        var total = 0, n = 0;
        for (var s = 0.0; s < IntroPainter.length; s += .09, n++) {
          total += await frame((c) => IntroPainter(() => s, logo).paint(c, size));
        }
        debugPrint('açılış: ${total ~/ n} µs/kare');
        final world = TourWorld();
        total = n = 0;
        for (var at = 0.0; at <= 5.001; at += .125, n++) {
          world
            ..at = at
            ..time += .13
            ..green = at > 2.1;
          if (at > 4.9 && world.finishedAt < 0) world.finishedAt = world.time - 1;
          total += await frame((c) => world.paint(c, size));
        }
        debugPrint('tur: ${total ~/ n} µs/kare');
        expect(Scene.detail, 0);
      }));
}
